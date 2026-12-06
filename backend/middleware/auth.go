package middleware

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"log"
	"net/http"
	"os"
	"strings"
	"time"

	"gestboutique-backend/database"

	"github.com/golang-jwt/jwt/v5"
)

const (
	TokenLifetime = 30 * 24 * time.Hour
)

// Limites de connexions simultanées par appareil.
const (
	MaxAdminDevices     = 2
	MaxSecretaryDevices = 1
)

var jwtSecret []byte

type Claims struct {
	StoreID string `json:"store_id"`
	Role    string `json:"role"`
	Login   string `json:"login"`
	jwt.RegisteredClaims
}

type contextKey string

const claimsKey contextKey = "claims"

// chemins /api publics : pas de jeton requis (connexion, vérification email,
// réinitialisation, licences, administration du panneau).
var publicAPIPaths = map[string]bool{
	"/api/login":                       true,
	"/api/account/recover":             true,
	"/api/admin/login":                 true,
	"/api/check-unique":                true,
	"/api/auth/send-verification":      true,
	"/api/auth/verify-email":           true,
	"/api/auth/resend-code":            true,
	"/api/auth/forgot-password":        true,
	"/api/auth/reset-password":         true,
	"/api/auth/change-password":        true,
	"/api/auth/change-login":           true,
	"/api/heartbeat":                   true,
	"/api/register":                    true,
	"/api/license/activate":            true,
	"/api/license/verify":              true,
	"/api/license/offline-activate":    true,
	"/api/admin/db-size":               true,
	"/api/admin/store-sizes":           true,
	"/api/admin/overview":              true,
	"/api/admin/sync-mode":             true, // protégé par adminProtected
}

// Roles possibles dans le JWT :
//   - "admin"      : administrateur d'une boutique
//   - "secretaire" : secrétaire d'une boutique
//   - "app_admin"  : opérateur du panneau d'administration (accès global)
const (
	RoleStoreAdmin = "admin"
	RoleSecretary  = "secretaire"
	RoleAppAdmin   = "app_admin"
)

func Init() {
	if s := os.Getenv("JWT_SECRET"); s != "" {
		jwtSecret = []byte(s)
		return
	}
	b := make([]byte, 32)
	if _, err := rand.Read(b); err != nil {
		panic(err)
	}
	jwtSecret = []byte(hex.EncodeToString(b))
	log.Println("[JWT] JWT_SECRET non fourni — secret aléatoire généré (les sessions expireront au redémarrage)")
}

func ensureSecret() {
	if len(jwtSecret) == 0 {
		Init()
	}
}

func GenerateToken(storeID, role, login string) (string, error) {
	ensureSecret()
	claims := Claims{
		StoreID: storeID,
		Role:    role,
		Login:   login,
		RegisteredClaims: jwt.RegisteredClaims{
			IssuedAt:  jwt.NewNumericDate(time.Now()),
			ExpiresAt: jwt.NewNumericDate(time.Now().Add(TokenLifetime)),
			Issuer:    "gestboutique",
		},
	}
	return jwt.NewWithClaims(jwt.SigningMethodHS256, claims).SignedString(jwtSecret)
}

func ClaimsFrom(r *http.Request) *Claims {
	if c, ok := r.Context().Value(claimsKey).(*Claims); ok {
		return c
	}
	return nil
}

// ValidateToken vérifie un jeton JWT et renvoie ses claims s'il est valide
// (signature + session active, sauf pour app_admin). Sert pour les routes
// protégées hors du middleware RequireAuth (ex. API du panneau admin).
func ValidateToken(tokenString string) (*Claims, bool) {
	ensureSecret()
	tokenString = strings.TrimSpace(tokenString)
	if tokenString == "" {
		return nil, false
	}
	token, err := jwt.ParseWithClaims(tokenString, &Claims{}, func(t *jwt.Token) (interface{}, error) {
		if _, ok := t.Method.(*jwt.SigningMethodHMAC); !ok {
			return nil, fmt.Errorf("méthode de signature inattendue: %v", t.Header["alg"])
		}
		return jwtSecret, nil
	})
	if err != nil || !token.Valid {
		return nil, false
	}
	claims, ok := token.Claims.(*Claims)
	if !ok {
		return nil, false
	}
	if claims.Role != RoleAppAdmin && !SessionExists(tokenString) {
		return nil, false
	}
	return claims, true
}

func sha256Hex(s string) string {
	h := sha256.Sum256([]byte(s))
	return hex.EncodeToString(h[:])
}

func newSessionID() string {
	b := make([]byte, 16)
	if _, err := rand.Read(b); err != nil {
		return fmt.Sprintf("%d", time.Now().UnixNano())
	}
	return hex.EncodeToString(b)
}

// RegisterSession enregistre la session d'un appareil. Si l'appareil se
// reconnecte, sa session est simplement mise à jour. Si un NOUVEL appareil
// dépasse la limite (admin=2, secrétaire=1), la session la plus ancienne est
// supprimée (déconnexion automatique du plus ancien appareil).
func RegisterSession(accountType, accountID, storeID, deviceID, token string) {
	if deviceID == "" {
		return
	}
	tokenHash := sha256Hex(token)
	limit := MaxAdminDevices
	if accountType == "secretary" {
		limit = MaxSecretaryDevices
	}

	res, err := database.DB.Exec(
		"UPDATE sessions SET token_hash = ?, last_seen_at = NOW() WHERE account_type = ? AND account_id = ? AND device_id = ?",
		tokenHash, accountType, accountID, deviceID,
	)
	if err == nil {
		if n, _ := res.RowsAffected(); n > 0 {
			return
		}
	}

	var count int
	database.DB.QueryRow(
		"SELECT COUNT(*) FROM sessions WHERE account_type = ? AND account_id = ?",
		accountType, accountID,
	).Scan(&count)
	if count >= limit {
		database.DB.Exec(
			"DELETE FROM sessions WHERE account_type = ? AND account_id = ? ORDER BY last_seen_at ASC, created_at ASC LIMIT 1",
			accountType, accountID,
		)
	}
	database.DB.Exec(
		"INSERT INTO sessions (id, account_type, account_id, store_id, device_id, token_hash, created_at, last_seen_at) VALUES (?, ?, ?, ?, ?, ?, NOW(), NOW())",
		newSessionID(), accountType, accountID, storeID, deviceID, tokenHash,
	)
}

// SessionExists vérifie qu'un jeton correspond à une session active.
func SessionExists(token string) bool {
	var count int
	database.DB.QueryRow("SELECT COUNT(*) FROM sessions WHERE token_hash = ?", sha256Hex(token)).Scan(&count)
	return count > 0
}

// DeleteSessionByToken supprime la session d'un jeton (déconnexion).
func DeleteSessionByToken(token string) {
	database.DB.Exec("DELETE FROM sessions WHERE token_hash = ?", sha256Hex(token))
}

func CanAccessStore(r *http.Request, storeID string) bool {
	c := ClaimsFrom(r)
	if c == nil {
		return false
	}
	if c.Role == RoleAppAdmin {
		return true
	}
	return c.StoreID == storeID
}

func RequireAuth(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		ensureSecret()

		// Chemins publics : pas d'authentification requise.
		if publicAPIPaths[r.URL.Path] ||
			(r.Method == http.MethodGet &&
				strings.HasPrefix(r.URL.Path, "/api/stores/") &&
				strings.HasSuffix(r.URL.Path, "/subscription")) {
			next.ServeHTTP(w, r)
			return
		}

		header := r.Header.Get("Authorization")
		parts := strings.SplitN(header, " ", 2)
		if len(parts) != 2 || !strings.EqualFold(parts[0], "Bearer") || strings.TrimSpace(parts[1]) == "" {
			respondError(w, http.StatusUnauthorized, "Authentification requise")
			return
		}

		token, err := jwt.ParseWithClaims(parts[1], &Claims{}, func(t *jwt.Token) (interface{}, error) {
			if _, ok := t.Method.(*jwt.SigningMethodHMAC); !ok {
				return nil, fmt.Errorf("méthode de signature inattendue: %v", t.Header["alg"])
			}
			return jwtSecret, nil
		})
		if err != nil || !token.Valid {
			respondError(w, http.StatusUnauthorized, "Session invalide ou expirée")
			return
		}

		claims, ok := token.Claims.(*Claims)
		if !ok {
			respondError(w, http.StatusUnauthorized, "Session invalide")
			return
		}

		// La session d'appareil doit être active (sauf app_admin du panneau).
		// Sinon, l'appareil a été déconnecté (remplacé par un plus récent).
		if claims.Role != RoleAppAdmin && !SessionExists(parts[1]) {
			respondError(w, http.StatusUnauthorized, "Session révoquée, veuillez vous reconnecter")
			return
		}

		ctx := context.WithValue(r.Context(), claimsKey, claims)
		next.ServeHTTP(w, r.WithContext(ctx))
	})
}

func RequireAdmin(next http.Handler) http.Handler {
	return RequireAuth(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		c := ClaimsFrom(r)
		if c == nil || c.Role != RoleAppAdmin {
			respondError(w, http.StatusForbidden, "Accès réservé à l'administration")
			return
		}
		next.ServeHTTP(w, r.WithContext(r.Context()))
	}))
}

func respondError(w http.ResponseWriter, status int, message string) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	fmt.Fprintf(w, `{"success":false,"message":%q}`, message)
}

var ErrNoClaims = errors.New("claims absents")