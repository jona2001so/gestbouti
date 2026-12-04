package handlers

import (
	"database/sql"
	"encoding/json"
	"fmt"
	"log"
	"math/rand"
	"net/http"
	"strings"
	"time"

	"gestboutique-backend/database"
	"gestboutique-backend/services"

	"github.com/google/uuid"
)

var verificationRateLimit = newRateLimiter(1, time.Minute)

func generateCode() string {
	code := rand.Intn(900000) + 100000
	return fmt.Sprintf("%d", code)
}

func SendVerification(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Email   string `json:"email"`
		Name    string `json:"name"`
		Login   string `json:"login"`
		Password string `json:"password"`
		DisplayID string `json:"displayId"`
		Phone   string `json:"phone"`
	}
	if !decodeJSON(w, r, &req) {
		return
	}

	req.Email = strings.TrimSpace(strings.ToLower(req.Email))
	if req.Email == "" || req.Login == "" || req.Password == "" || req.Name == "" {
		respondError(w, http.StatusBadRequest, "Tous les champs sont requis")
		return
	}

	if !verificationRateLimit.allow(clientIP(r)) {
		respondError(w, http.StatusTooManyRequests, "Veuillez patienter avant de demander un nouveau code")
		return
	}

	var existsEmail string
	database.DB.QueryRow("SELECT email FROM stores WHERE LOWER(email) = ?", req.Email).Scan(&existsEmail)
	if existsEmail != "" {
		respondError(w, http.StatusConflict, "Cet email est déjà associé à un compte")
		return
	}

	database.DB.Exec("DELETE FROM verification_codes WHERE email = ? AND purpose = 'signup' AND used = FALSE", req.Email)

	code := generateCode()
	storeData, _ := json.Marshal(map[string]interface{}{
		"name":          req.Name,
		"login":         req.Login,
		"password":      req.Password,
		"email":         req.Email,
		"displayId":     req.DisplayID,
		"phone":         req.Phone,
		"backupEnabled": true,
	})

	expiresAt := time.Now().Add(30 * time.Minute)

	_, err := database.DB.Exec(
		"INSERT INTO verification_codes (id, email, code, purpose, store_data, expires_at) VALUES (?, ?, ?, 'signup', ?, ?)",
		uuid.New().String(), req.Email, code, string(storeData), expiresAt,
	)
	if err != nil {
		log.Printf("[VERIFY] DB insert error: %v", err)
		respondError(w, http.StatusInternalServerError, "Erreur serveur")
		return
	}

	if err := services.SendVerificationEmail(req.Email, code); err != nil {
		log.Printf("[VERIFY] Email send error: %v", err)
		respondError(w, http.StatusInternalServerError, "Erreur lors de l'envoi de l'email de vérification")
		return
	}

	respondSuccess(w, map[string]interface{}{
		"message":   "Code de vérification envoyé",
		"expiresAt": expiresAt.Format(time.RFC3339),
	})
}

func VerifyEmail(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Email string `json:"email"`
		Code  string `json:"code"`
	}
	if !decodeJSON(w, r, &req) {
		return
	}

	req.Email = strings.TrimSpace(strings.ToLower(req.Email))
	req.Code = strings.TrimSpace(req.Code)

	if req.Email == "" || req.Code == "" {
		respondError(w, http.StatusBadRequest, "Email et code requis")
		return
	}

	var id, storeData string
	var attempts int
	var expiresAt time.Time

	err := database.DB.QueryRow(
		"SELECT id, store_data, attempts, expires_at FROM verification_codes WHERE email = ? AND purpose = 'signup' AND used = FALSE AND code = ?",
		req.Email, req.Code,
	).Scan(&id, &storeData, &attempts, &expiresAt)

	if err == sql.ErrNoRows {
		database.DB.Exec("UPDATE verification_codes SET attempts = attempts + 1 WHERE email = ? AND purpose = 'signup' AND used = FALSE", req.Email)

		var remaining int
		database.DB.QueryRow(
			"SELECT 5 - attempts FROM verification_codes WHERE email = ? AND purpose = 'signup' AND used = FALSE",
			req.Email,
		).Scan(&remaining)
		if remaining <= 0 {
			respondError(w, http.StatusForbidden, "Trop de tentatives. Demandez un nouveau code.")
			return
		}
		respondError(w, http.StatusBadRequest, fmt.Sprintf("Code incorrect. %d tentative(s) restante(s).", remaining))
		return
	}

	if err != nil {
		log.Printf("[VERIFY] DB query error: %v", err)
		respondError(w, http.StatusInternalServerError, "Erreur serveur")
		return
	}

	if time.Now().After(expiresAt) {
		database.DB.Exec("UPDATE verification_codes SET used = TRUE WHERE id = ?", id)
		respondError(w, http.StatusForbidden, "Code expiré. Demandez un nouveau code.")
		return
	}

	if attempts >= 5 {
		database.DB.Exec("UPDATE verification_codes SET used = TRUE WHERE id = ?", id)
		respondError(w, http.StatusForbidden, "Trop de tentatives. Demandez un nouveau code.")
		return
	}

	var storeDataMap map[string]interface{}
	if err := json.Unmarshal([]byte(storeData), &storeDataMap); err != nil {
		respondError(w, http.StatusInternalServerError, "Erreur interne")
		return
	}

	storeID := uuid.New().String()
	displayID, _ := storeDataMap["displayId"].(string)
	name, _ := storeDataMap["name"].(string)
	login, _ := storeDataMap["login"].(string)
	password, _ := storeDataMap["password"].(string)
	email, _ := storeDataMap["email"].(string)
	backupEnabled, _ := storeDataMap["backupEnabled"].(bool)
	phone, _ := storeDataMap["phone"].(string)

	if displayID == "" {
		displayID = generateDisplayID()
	}

	// Unicité globale des logins : ni administrateur, ni secrétaire ne doit
	// déjà utiliser ce login avant de créer le compte.
	var loginExists int
	database.DB.QueryRow("SELECT COUNT(*) FROM stores WHERE admin_login = ?", login).Scan(&loginExists)
	if loginExists > 0 {
		respondError(w, http.StatusConflict, "Ce login administrateur est déjà utilisé")
		return
	}
	database.DB.QueryRow("SELECT COUNT(*) FROM secretaries WHERE login = ?", login).Scan(&loginExists)
	if loginExists > 0 {
		respondError(w, http.StatusConflict, "Ce login est déjà utilisé par un secrétaire ou surveillant")
		return
	}

	hashedPassword := hashPassword(sha256Hex(password))

	_, err = database.DB.Exec(
		`INSERT INTO stores (id, display_id, name, admin_login, admin_password, email, phone, backup_enabled, is_verified, created_at, updated_at)
		 VALUES (?, ?, ?, ?, ?, ?, ?, ?, TRUE, NOW(), NOW())`,
		storeID, displayID, name, login, hashedPassword, email, phone, backupEnabled,
	)
	if err != nil {
		log.Printf("[VERIFY] Store insert error: %v", err)
		respondError(w, http.StatusInternalServerError, "Erreur lors de la création du compte")
		return
	}

	database.DB.Exec("UPDATE verification_codes SET used = TRUE WHERE id = ?", id)

	database.DB.Exec(
		`INSERT INTO subscriptions (id, store_id, is_active, plan_type, is_trial, start_date, expiry_date, auto_renew, created_at, updated_at)
		 VALUES (?, ?, TRUE, 3, TRUE, NOW(), DATE_ADD(NOW(), INTERVAL 14 DAY), TRUE, NOW(), NOW())`,
		uuid.New().String(), storeID,
	)

	log.Printf("[VERIFY] Compte créé: id=%s, displayId=%s, email=%s", storeID, displayID, email)

	respondSuccess(w, map[string]interface{}{
		"message":   "Compte créé avec succès",
		"displayId": displayID,
		"storeId":   storeID,
	})
}

func ResendCode(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Email string `json:"email"`
	}
	if !decodeJSON(w, r, &req) {
		return
	}

	req.Email = strings.TrimSpace(strings.ToLower(req.Email))
	if req.Email == "" {
		respondError(w, http.StatusBadRequest, "Email requis")
		return
	}

	if !verificationRateLimit.allow(clientIP(r)) {
		respondError(w, http.StatusTooManyRequests, "Veuillez patienter avant de demander un nouveau code")
		return
	}

	var storeData sql.NullString
	err := database.DB.QueryRow(
		"SELECT store_data FROM verification_codes WHERE email = ? AND purpose = 'signup' AND used = FALSE ORDER BY created_at DESC LIMIT 1",
		req.Email,
	).Scan(&storeData)

	if err != nil || !storeData.Valid {
		respondError(w, http.StatusBadRequest, "Aucune inscription en cours pour cet email")
		return
	}

	database.DB.Exec("DELETE FROM verification_codes WHERE email = ? AND purpose = 'signup' AND used = FALSE", req.Email)

	code := generateCode()
	expiresAt := time.Now().Add(30 * time.Minute)

	_, err = database.DB.Exec(
		"INSERT INTO verification_codes (id, email, code, purpose, store_data, expires_at) VALUES (?, ?, ?, 'signup', ?, ?)",
		uuid.New().String(), req.Email, code, storeData.String, expiresAt,
	)
	if err != nil {
		log.Printf("[VERIFY] Resend DB error: %v", err)
		respondError(w, http.StatusInternalServerError, "Erreur serveur")
		return
	}

	if err := services.SendVerificationEmail(req.Email, code); err != nil {
		log.Printf("[VERIFY] Resend email error: %v", err)
		respondError(w, http.StatusInternalServerError, "Erreur lors de l'envoi de l'email")
		return
	}

	respondSuccess(w, map[string]interface{}{
		"message":   "Nouveau code envoyé",
		"expiresAt": expiresAt.Format(time.RFC3339),
	})
}
