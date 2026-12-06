package handlers

// Abonnements sécurisés.
//
// * Seul le serveur décide d'un abonnement : l'administration (Gest-Admin),
//   un paiement FedaPay vérifié ici, ou un code d'activation validé ici.
//   Une application ne peut plus s'accorder elle-même un abonnement.
// * Chaque abonnement est livré avec un « certificat » signé (Ed25519).
//   L'application le range dans Firebase : si le serveur est en panne, les
//   appareils lisent ce certificat, impossible à falsifier sans la clé privée.

import (
	"bytes"
	"crypto/ed25519"
	"crypto/x509"
	"database/sql"
	"encoding/base64"
	"encoding/json"
	"encoding/pem"
	"errors"
	"fmt"
	"io"
	"log"
	"net/http"
	"os"
	"strings"
	"sync"
	"time"

	"gestboutique-backend/database"
	"gestboutique-backend/middleware"
	"gestboutique-backend/models"

	"github.com/google/uuid"
)

// Tarifs mensuels (FCFA) par formule — identiques à l'application.
// L'offre « annuelle » = 6 mois pour le prix de 5.
var planMonthlyFee = map[int]int{0: 15000, 1: 30000, 2: 45000, 3: 60000}

const trialDays = 14

// Service FedaPay local (même serveur).
func fedapayServiceURL() string {
	if u := strings.TrimSpace(os.Getenv("FEDAPAY_SERVICE_URL")); u != "" {
		return strings.TrimRight(u, "/")
	}
	return "http://127.0.0.1:3000"
}

// ─── Clé de signature ─────────────────────────────────────────────────────

var (
	signOnce sync.Once
	signKey  ed25519.PrivateKey
	signErr  error
)

func subscriptionSigningKey() (ed25519.PrivateKey, error) {
	signOnce.Do(func() {
		path := strings.TrimSpace(os.Getenv("SUBSCRIPTION_SIGNING_KEY"))
		if path == "" {
			path = "/etc/gest-sub-signing.pem"
		}
		raw, err := os.ReadFile(path)
		if err != nil {
			signErr = err
			return
		}
		block, _ := pem.Decode(raw)
		if block == nil {
			signErr = errors.New("clé de signature illisible")
			return
		}
		k, err := x509.ParsePKCS8PrivateKey(block.Bytes)
		if err != nil {
			signErr = err
			return
		}
		ek, ok := k.(ed25519.PrivateKey)
		if !ok {
			signErr = errors.New("clé de signature : Ed25519 attendue")
			return
		}
		signKey = ek
	})
	return signKey, signErr
}

// subscriptionCertificate : « charge utile en base64url » + "." + signature.
func subscriptionCertificate(s *models.Subscription) string {
	key, err := subscriptionSigningKey()
	if err != nil || s == nil {
		if err != nil {
			log.Printf("[ABONNEMENT] certificat indisponible: %v", err)
		}
		return ""
	}
	var expiry int64
	if s.ExpiryDate != nil {
		expiry = s.ExpiryDate.UnixMilli()
	}
	payload, _ := json.Marshal(map[string]interface{}{
		"v":                     1,
		"storeId":               s.StoreID,
		"isActive":              s.IsActive,
		"planType":              s.PlanType,
		"isAnnual":              s.IsAnnual,
		"isTrial":               s.IsTrial,
		"extraSecretariesCount": s.ExtraSecretariesCount,
		"expiryDate":            expiry,
		"issuedAt":              time.Now().UnixMilli(),
	})
	p := base64.RawURLEncoding.EncodeToString(payload)
	sig := ed25519.Sign(key, []byte(p))
	return p + "." + base64.RawURLEncoding.EncodeToString(sig)
}

// ─── Lecture / écriture ───────────────────────────────────────────────────

func loadSubscription(storeID string) (*models.Subscription, error) {
	var s models.Subscription
	err := database.DB.QueryRow("SELECT id, store_id, is_active, plan_type, is_annual, start_date, expiry_date, last_payment_date, extra_secretaries_count, auto_renew, is_trial FROM subscriptions WHERE store_id = ? ORDER BY is_active DESC, expiry_date DESC LIMIT 1", storeID).
		Scan(&s.ID, &s.StoreID, &s.IsActive, &s.PlanType, &s.IsAnnual, &s.StartDate, &s.ExpiryDate, &s.LastPaymentDate, &s.ExtraSecretariesCount, &s.AutoRenew, &s.IsTrial)
	if err != nil {
		return nil, err
	}
	return &s, nil
}

// ensureTrial crée l'essai gratuit d'une boutique qui n'a pas encore
// d'abonnement : 14 jours à partir de la création de la boutique (un compte
// ancien n'obtient donc pas de nouvel essai).
func ensureTrial(storeID string) (*models.Subscription, error) {
	var created sql.NullTime
	if err := database.DB.QueryRow("SELECT created_at FROM stores WHERE id = ?", storeID).Scan(&created); err != nil {
		return nil, err
	}
	start := time.Now()
	if created.Valid {
		start = created.Time
	}
	expiry := start.AddDate(0, 0, trialDays)
	now := time.Now()
	s := &models.Subscription{
		ID: uuid.New().String(), StoreID: storeID, IsActive: true, PlanType: 3,
		StartDate: &start, ExpiryDate: &expiry, LastPaymentDate: &now, AutoRenew: true, IsTrial: true,
	}
	_, err := database.DB.Exec(
		"INSERT INTO subscriptions (id, store_id, is_active, plan_type, is_annual, start_date, expiry_date, last_payment_date, extra_secretaries_count, auto_renew, is_trial) VALUES (?, ?, TRUE, 3, FALSE, ?, ?, ?, 0, TRUE, TRUE)",
		s.ID, storeID, start, expiry, now)
	if err != nil {
		return nil, err
	}
	return s, nil
}

// extendSubscription prolonge (ou démarre) l'abonnement d'une boutique.
func extendSubscription(storeID string, planType int, isAnnual bool, extraSecretaries int, days int) (*models.Subscription, error) {
	now := time.Now()
	cur, err := loadSubscription(storeID)
	if err != nil && err != sql.ErrNoRows {
		return nil, err
	}
	base := now
	if cur != nil && cur.IsActive && !cur.IsTrial && cur.ExpiryDate != nil && cur.ExpiryDate.After(now) {
		base = *cur.ExpiryDate
	}
	expiry := base.AddDate(0, 0, days)
	if cur == nil {
		_, err = database.DB.Exec(
			"INSERT INTO subscriptions (id, store_id, is_active, plan_type, is_annual, start_date, expiry_date, last_payment_date, extra_secretaries_count, auto_renew, is_trial) VALUES (?, ?, TRUE, ?, ?, ?, ?, ?, ?, TRUE, FALSE)",
			uuid.New().String(), storeID, planType, isAnnual, now, expiry, now, extraSecretaries)
	} else {
		_, err = database.DB.Exec(
			"UPDATE subscriptions SET is_active = TRUE, plan_type = ?, is_annual = ?, expiry_date = ?, last_payment_date = ?, extra_secretaries_count = ?, is_trial = FALSE WHERE store_id = ?",
			planType, isAnnual, expiry, now, extraSecretaries, storeID)
	}
	if err != nil {
		return nil, err
	}
	return loadSubscription(storeID)
}

func subscriptionResponse(s *models.Subscription) map[string]interface{} {
	b, _ := json.Marshal(s)
	var m map[string]interface{}
	_ = json.Unmarshal(b, &m)
	m["certificate"] = subscriptionCertificate(s)
	return m
}

func requireStoreClaims(w http.ResponseWriter, r *http.Request) *middleware.Claims {
	c := middleware.ClaimsFrom(r)
	if c == nil || strings.TrimSpace(c.StoreID) == "" {
		respondError(w, http.StatusUnauthorized, "Authentification requise")
		return nil
	}
	return c
}

// ─── Paiement FedaPay ─────────────────────────────────────────────────────

func ensureSubscriptionPaymentsTable() {
	_, _ = database.DB.Exec(`CREATE TABLE IF NOT EXISTS subscription_payments (
		transaction_id VARCHAR(64) NOT NULL PRIMARY KEY,
		store_id VARCHAR(64) NOT NULL,
		kind VARCHAR(16) NOT NULL,
		plan_type INT NOT NULL,
		is_annual BOOLEAN NOT NULL DEFAULT FALSE,
		amount INT NOT NULL DEFAULT 0,
		created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
		INDEX idx_store (store_id)
	)`)
}

var payTableOnce sync.Once

func fetchJSON(method, url string, body interface{}) (map[string]interface{}, int, error) {
	var rd io.Reader
	if body != nil {
		b, _ := json.Marshal(body)
		rd = bytes.NewReader(b)
	}
	req, err := http.NewRequest(method, url, rd)
	if err != nil {
		return nil, 0, err
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Accept", "application/json")
	client := &http.Client{Timeout: 25 * time.Second}
	resp, err := client.Do(req)
	if err != nil {
		return nil, 0, err
	}
	defer resp.Body.Close()
	var m map[string]interface{}
	if err := json.NewDecoder(resp.Body).Decode(&m); err != nil {
		return nil, resp.StatusCode, err
	}
	return m, resp.StatusCode, nil
}

// ActivatePaidSubscription : POST /api/subscription/activate-payment
// {transactionId, planType, isAnnual, extraSecretaries}
func ActivatePaidSubscription(w http.ResponseWriter, r *http.Request) {
	c := requireStoreClaims(w, r)
	if c == nil {
		return
	}
	var req struct {
		TransactionID    json.Number `json:"transactionId"`
		PlanType         int         `json:"planType"`
		IsAnnual         bool        `json:"isAnnual"`
		ExtraSecretaries int         `json:"extraSecretaries"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		respondError(w, http.StatusBadRequest, "Données invalides")
		return
	}
	txn := strings.TrimSpace(req.TransactionID.String())
	fee, ok := planMonthlyFee[req.PlanType]
	if txn == "" || txn == "0" || !ok || req.ExtraSecretaries < 0 {
		respondError(w, http.StatusBadRequest, "Données invalides")
		return
	}
	payTableOnce.Do(ensureSubscriptionPaymentsTable)

	// Déjà appliqué ? (l'application peut redemander plusieurs fois)
	var owner string
	if err := database.DB.QueryRow("SELECT store_id FROM subscription_payments WHERE transaction_id = ?", txn).Scan(&owner); err == nil {
		if owner != c.StoreID {
			respondError(w, http.StatusConflict, "Paiement déjà utilisé par une autre boutique")
			return
		}
		s, err := loadSubscription(c.StoreID)
		if err != nil {
			respondError(w, http.StatusInternalServerError, "Erreur serveur")
			return
		}
		respondSuccess(w, subscriptionResponse(s))
		return
	}

	// Vérification auprès de FedaPay (via le service de paiement local).
	data, _, err := fetchJSON("GET", fedapayServiceURL()+"/verify-payment/"+txn, nil)
	if err != nil {
		respondError(w, http.StatusBadGateway, "Vérification du paiement impossible, réessayez")
		return
	}
	status, _ := data["status"].(string)
	var amount float64
	if t, ok := data["transaction"].(map[string]interface{}); ok {
		amount, _ = t["amount"].(float64)
	}
	if status != "approved" {
		respondError(w, http.StatusPaymentRequired, "Paiement non confirmé ("+status+")")
		return
	}
	expected := fee
	days := 30
	if req.IsAnnual {
		expected = fee * 5
		days = 180
	}
	if int(amount) < expected {
		log.Printf("[ABONNEMENT] montant insuffisant txn=%s boutique=%s montant=%v attendu=%d", txn, c.StoreID, amount, expected)
		respondError(w, http.StatusPaymentRequired, "Montant payé insuffisant pour cette formule")
		return
	}
	res, err := database.DB.Exec(
		"INSERT IGNORE INTO subscription_payments (transaction_id, store_id, kind, plan_type, is_annual, amount) VALUES (?, ?, 'fedapay', ?, ?, ?)",
		txn, c.StoreID, req.PlanType, req.IsAnnual, int(amount))
	if err != nil {
		respondError(w, http.StatusInternalServerError, "Erreur serveur")
		return
	}
	if n, _ := res.RowsAffected(); n == 0 {
		respondError(w, http.StatusConflict, "Paiement déjà utilisé")
		return
	}
	s, err := extendSubscription(c.StoreID, req.PlanType, req.IsAnnual, req.ExtraSecretaries, days)
	if err != nil {
		respondError(w, http.StatusInternalServerError, "Erreur serveur")
		return
	}
	log.Printf("[ABONNEMENT] paiement %s appliqué : boutique=%s formule=%d jours=%d", txn, c.StoreID, req.PlanType, days)
	respondSuccess(w, subscriptionResponse(s))
}

// RedeemActivationCode : POST /api/subscription/redeem-code {code}
func RedeemActivationCode(w http.ResponseWriter, r *http.Request) {
	c := requireStoreClaims(w, r)
	if c == nil {
		return
	}
	var req struct {
		Code string `json:"code"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil || strings.TrimSpace(req.Code) == "" {
		respondError(w, http.StatusBadRequest, "Code requis")
		return
	}
	data, status, err := fetchJSON("POST", fedapayServiceURL()+"/activation-codes/validate", map[string]string{
		"code": strings.ToUpper(strings.TrimSpace(req.Code)), "store_id": c.StoreID,
	})
	if err != nil {
		respondError(w, http.StatusBadGateway, "Service d'activation indisponible, réessayez")
		return
	}
	if ok, _ := data["success"].(bool); !ok || status != http.StatusOK {
		msg, _ := data["message"].(string)
		if msg == "" {
			msg = "Code invalide"
		}
		respondError(w, http.StatusBadRequest, msg)
		return
	}
	plans := map[string]int{"soloStandard": 0, "soloPro": 1, "soloProDb": 2, "soloProMulti": 3}
	planName, _ := data["plan_type"].(string)
	plan, ok := plans[planName]
	if !ok {
		plan = 3
	}
	months := 6
	if m, ok := data["duration_months"].(float64); ok && m > 0 {
		months = int(m)
	}
	payTableOnce.Do(ensureSubscriptionPaymentsTable)
	database.DB.Exec(
		"INSERT IGNORE INTO subscription_payments (transaction_id, store_id, kind, plan_type, is_annual, amount) VALUES (?, ?, 'code', ?, FALSE, 0)",
		"code:"+strings.ToUpper(strings.TrimSpace(req.Code)), c.StoreID, plan)
	s, err := extendSubscription(c.StoreID, plan, false, 0, months*30)
	if err != nil {
		respondError(w, http.StatusInternalServerError, "Erreur serveur")
		return
	}
	log.Printf("[ABONNEMENT] code appliqué : boutique=%s formule=%d mois=%d", c.StoreID, plan, months)
	respondSuccess(w, map[string]interface{}{
		"subscription": subscriptionResponse(s),
		"message":      fmt.Sprintf("%d mois d'abonnement activés", months),
	})
}
