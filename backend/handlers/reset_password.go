package handlers

import (
	"database/sql"
	"crypto/rand"
	"encoding/hex"
	"fmt"
	"log"
	"net/http"
	"os"
	"strings"
	"time"

	"gestboutique-backend/database"
	"gestboutique-backend/services"

	"github.com/google/uuid"
)

var resetRateLimit = newRateLimiter(3, 5*time.Minute)

func generateResetToken() string {
	b := make([]byte, 32)
	rand.Read(b)
	return hex.EncodeToString(b)
}

func ForgotPassword(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Email string `json:"email"`
		Login string `json:"login"`
	}
	if !decodeJSON(w, r, &req) {
		return
	}

	req.Email = strings.TrimSpace(strings.ToLower(req.Email))
	req.Login = strings.TrimSpace(req.Login)
	if req.Email == "" {
		respondError(w, http.StatusBadRequest, "Email requis")
		return
	}

	if !resetRateLimit.allow(clientIP(r)) {
		respondError(w, http.StatusTooManyRequests, "Trop de demandes. Patientez quelques minutes.")
		return
	}

	var storeID, storeEmail string
	var err error
	if req.Login != "" {
		err = database.DB.QueryRow(
			"SELECT id, email FROM stores WHERE LOWER(email) = ? AND admin_login = ? AND is_verified = TRUE",
			req.Email, req.Login,
		).Scan(&storeID, &storeEmail)
		if err == sql.ErrNoRows {
			// Vérifier si l'email existe mais le login ne correspond pas
			var exists int
			database.DB.QueryRow("SELECT COUNT(*) FROM stores WHERE LOWER(email) = ? AND is_verified = TRUE", req.Email).Scan(&exists)
			if exists > 0 {
				respondError(w, http.StatusUnauthorized, "Le login ne correspond pas à cet email")
				return
			}
			respondError(w, http.StatusNotFound, "Aucun compte trouvé avec cet email")
			return
		}
	} else {
		err = database.DB.QueryRow(
			"SELECT id, email FROM stores WHERE LOWER(email) = ? AND is_verified = TRUE",
			req.Email,
		).Scan(&storeID, &storeEmail)
		if err == sql.ErrNoRows {
			respondError(w, http.StatusNotFound, "Aucun compte trouvé avec cet email")
			return
		}
	}

	if err != nil {
		log.Printf("[RESET] Email not found: %s", req.Email)
		respondSuccess(w, map[string]interface{}{
			"message": "Si cet email existe, un lien de réinitialisation vous a été envoyé.",
		})
		return
	}

	database.DB.Exec("DELETE FROM password_reset_tokens WHERE email = ? AND used = FALSE", req.Email)

	token := generateResetToken()
	expiresAt := time.Now().Add(1 * time.Hour)

	_, err = database.DB.Exec(
		"INSERT INTO password_reset_tokens (id, email, token, expires_at) VALUES (?, ?, ?, ?)",
		uuid.New().String(), req.Email, token, expiresAt,
	)
	if err != nil {
		log.Printf("[RESET] DB insert error: %v", err)
		respondError(w, http.StatusInternalServerError, "Erreur serveur")
		return
	}

	webBaseURL := os.Getenv("WEB_BASE_URL")
	if webBaseURL == "" {
		webBaseURL = "https://gest-boutique.com"
	}
	resetURL := fmt.Sprintf("%s/#/reset-password?token=%s", webBaseURL, token)

	if err := services.SendResetPasswordEmail(req.Email, resetURL); err != nil {
		log.Printf("[RESET] Email send error: %v", err)
		respondError(w, http.StatusInternalServerError, "Erreur lors de l'envoi de l'email")
		return
	}

	log.Printf("[RESET] Email envoyé à %s (storeID=%s)", req.Email, storeID)
	respondSuccess(w, map[string]interface{}{
		"message": "Si cet email existe, un lien de réinitialisation vous a été envoyé.",
	})
}

func ResetPassword(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Token       string `json:"token"`
		NewPassword string `json:"newPassword"`
	}
	if !decodeJSON(w, r, &req) {
		return
	}

	req.Token = strings.TrimSpace(req.Token)
	req.NewPassword = strings.TrimSpace(req.NewPassword)

	if req.Token == "" || req.NewPassword == "" {
		respondError(w, http.StatusBadRequest, "Token et nouveau mot de passe requis")
		return
	}

	if len(req.NewPassword) < 6 {
		respondError(w, http.StatusBadRequest, "Le mot de passe doit contenir au moins 6 caractères")
		return
	}

	var id, email string
	var expiresAt time.Time
	var used bool

	err := database.DB.QueryRow(
		"SELECT id, email, expires_at, used FROM password_reset_tokens WHERE token = ?",
		req.Token,
	).Scan(&id, &email, &expiresAt, &used)

	if err != nil {
		respondError(w, http.StatusBadRequest, "Lien invalide ou expiré")
		return
	}

	if used {
		respondError(w, http.StatusBadRequest, "Ce lien a déjà été utilisé")
		return
	}

	if time.Now().After(expiresAt) {
		database.DB.Exec("UPDATE password_reset_tokens SET used = TRUE WHERE id = ?", id)
		respondError(w, http.StatusForbidden, "Ce lien a expiré. Demandez un nouveau lien.")
		return
	}

	hashedPassword := hashPassword(sha256Hex(req.NewPassword))

	_, err = database.DB.Exec(
		"UPDATE stores SET admin_password = ?, updated_at = NOW() WHERE LOWER(email) = ?",
		hashedPassword, email,
	)
	if err != nil {
		log.Printf("[RESET] Password update error: %v", err)
		respondError(w, http.StatusInternalServerError, "Erreur lors de la mise à jour du mot de passe")
		return
	}

	database.DB.Exec("UPDATE password_reset_tokens SET used = TRUE WHERE id = ?", id)

	log.Printf("[RESET] Mot de passe réinitialisé pour %s", email)
	respondSuccess(w, map[string]interface{}{
		"message": "Mot de passe réinitialisé avec succès. Vous pouvez vous connecter.",
	})
}
