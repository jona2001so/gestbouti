package handlers

import (
	"database/sql"
	"net/http"
	"strings"
	"time"

	"gestboutique-backend/database"
)

var changePasswordLimiter = newRateLimiter(5, time.Minute)
var changeLoginLimiter = newRateLimiter(5, time.Minute)

// ChangePassword permet à un administrateur de boutique ou à un secrétaire
// de modifier son propre mot de passe. Le mot de passe actuel est requis.
func ChangePassword(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Login           string `json:"login"`
		CurrentPassword string `json:"currentPassword"`
		NewPassword     string `json:"newPassword"`
	}
	if !decodeJSON(w, r, &req) {
		return
	}

	req.Login = strings.TrimSpace(req.Login)
	if req.Login == "" || req.CurrentPassword == "" || req.NewPassword == "" {
		respondError(w, http.StatusBadRequest, "Login, mot de passe actuel et nouveau mot de passe requis")
		return
	}
	if len(req.CurrentPassword) < 6 || len(req.NewPassword) < 6 {
		respondError(w, http.StatusBadRequest, "Le mot de passe doit contenir au moins 6 caractères")
		return
	}
	if !changePasswordLimiter.allow(clientIP(r)) {
		respondError(w, http.StatusTooManyRequests, "Trop de tentatives. Patientez quelques minutes.")
		return
	}

	currentHash := sha256Hex(req.CurrentPassword)
	newHash := hashPassword(sha256Hex(req.NewPassword))

	// Administrateur de boutique
	var storeID, storedHash string
	err := database.DB.QueryRow(
		"SELECT id, admin_password FROM stores WHERE admin_login = ?",
		req.Login,
	).Scan(&storeID, &storedHash)

	switch {
	case err == nil:
		// Accepter les deux formats de hash (bcrypt brut ou bcrypt sha256(raw))
		if !checkPassword(currentHash, storedHash) && !checkPassword(req.CurrentPassword, storedHash) {
			respondError(w, http.StatusUnauthorized, "Mot de passe actuel incorrect")
			return
		}
		if _, uerr := database.DB.Exec(
			"UPDATE stores SET admin_password = ?, updated_at = NOW() WHERE id = ?",
			newHash, storeID,
		); uerr != nil {
			respondError(w, http.StatusInternalServerError, "Erreur lors de la mise à jour du mot de passe")
			return
		}
		respondSuccess(w, map[string]interface{}{"message": "Mot de passe modifié avec succès", "role": "admin"})
		return
	case err != sql.ErrNoRows:
		respondError(w, http.StatusInternalServerError, err.Error())
		return
	}

	// Secrétaire
	var secID, secHash string
	secErr := database.DB.QueryRow(
		"SELECT id, password FROM secretaries WHERE login = ?",
		req.Login,
	).Scan(&secID, &secHash)

	switch {
	case secErr == nil:
		if !checkPassword(currentHash, secHash) && !checkPassword(req.CurrentPassword, secHash) {
			respondError(w, http.StatusUnauthorized, "Mot de passe actuel incorrect")
			return
		}
		if _, uerr := database.DB.Exec(
			"UPDATE secretaries SET password = ?, updated_at = NOW() WHERE id = ?",
			newHash, secID,
		); uerr != nil {
			respondError(w, http.StatusInternalServerError, "Erreur lors de la mise à jour du mot de passe")
			return
		}
		respondSuccess(w, map[string]interface{}{"message": "Mot de passe modifié avec succès", "role": "secretaire"})
		return
	case secErr != sql.ErrNoRows:
		respondError(w, http.StatusInternalServerError, secErr.Error())
		return
	}

	respondError(w, http.StatusNotFound, "Compte introuvable")
}

// ChangeLogin permet à un administrateur, un secrétaire ou un surveillant
// de modifier son propre login. Le mot de passe actuel est requis et le
// nouveau login doit être unique (administrateurs et secrétaires confondus).
func ChangeLogin(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Login           string `json:"login"`
		CurrentPassword string `json:"currentPassword"`
		NewLogin        string `json:"newLogin"`
	}
	if !decodeJSON(w, r, &req) {
		return
	}

	req.Login = strings.TrimSpace(req.Login)
	newLogin := strings.TrimSpace(req.NewLogin)
	if req.Login == "" || req.CurrentPassword == "" || newLogin == "" {
		respondError(w, http.StatusBadRequest, "Login, mot de passe actuel et nouveau login requis")
		return
	}
	if len(newLogin) < 3 {
		respondError(w, http.StatusBadRequest, "Le login doit contenir au moins 3 caractères")
		return
	}
	if strings.ContainsAny(newLogin, " \t") {
		respondError(w, http.StatusBadRequest, "Le login ne doit pas contenir d'espaces")
		return
	}
	if newLogin == req.Login {
		respondError(w, http.StatusBadRequest, "Le nouveau login est identique à l'actuel")
		return
	}
	if !changeLoginLimiter.allow(clientIP(r)) {
		respondError(w, http.StatusTooManyRequests, "Trop de tentatives. Patientez quelques minutes.")
		return
	}

	currentHash := sha256Hex(req.CurrentPassword)

	// Administrateur de boutique
	var storeID, storedHash string
	err := database.DB.QueryRow(
		"SELECT id, admin_password FROM stores WHERE admin_login = ?",
		req.Login,
	).Scan(&storeID, &storedHash)

	switch {
	case err == nil:
		// Accepter les deux formats de hash (bcrypt(raw) ou bcrypt(sha256(raw)))
		if !checkPassword(currentHash, storedHash) && !checkPassword(req.CurrentPassword, storedHash) {
			respondError(w, http.StatusUnauthorized, "Mot de passe actuel incorrect")
			return
		}
		if loginTaken(newLogin) {
			respondError(w, http.StatusConflict, "Ce login est déjà utilisé")
			return
		}
		if _, uerr := database.DB.Exec(
			"UPDATE stores SET admin_login = ?, updated_at = NOW() WHERE id = ?",
			newLogin, storeID,
		); uerr != nil {
			respondError(w, http.StatusInternalServerError, "Erreur lors de la mise à jour du login")
			return
		}
		respondSuccess(w, map[string]interface{}{"message": "Login modifié avec succès", "role": "admin"})
		return
	case err != sql.ErrNoRows:
		respondError(w, http.StatusInternalServerError, err.Error())
		return
	}

	// Secrétaire ou surveillant
	var secID, secHash string
	secErr := database.DB.QueryRow(
		"SELECT id, password FROM secretaries WHERE login = ?",
		req.Login,
	).Scan(&secID, &secHash)

	switch {
	case secErr == nil:
		if !checkPassword(currentHash, secHash) && !checkPassword(req.CurrentPassword, secHash) {
			respondError(w, http.StatusUnauthorized, "Mot de passe actuel incorrect")
			return
		}
		if loginTaken(newLogin) {
			respondError(w, http.StatusConflict, "Ce login est déjà utilisé")
			return
		}
		if _, uerr := database.DB.Exec(
			"UPDATE secretaries SET login = ?, updated_at = NOW() WHERE id = ?",
			newLogin, secID,
		); uerr != nil {
			respondError(w, http.StatusInternalServerError, "Erreur lors de la mise à jour du login")
			return
		}
		respondSuccess(w, map[string]interface{}{"message": "Login modifié avec succès", "role": "secretaire"})
		return
	case secErr != sql.ErrNoRows:
		respondError(w, http.StatusInternalServerError, secErr.Error())
		return
	}

	respondError(w, http.StatusNotFound, "Compte introuvable")
}

func loginTaken(login string) bool {
	var count int
	database.DB.QueryRow("SELECT COUNT(*) FROM stores WHERE admin_login = ?", login).Scan(&count)
	if count > 0 {
		return true
	}
	database.DB.QueryRow("SELECT COUNT(*) FROM secretaries WHERE login = ?", login).Scan(&count)
	return count > 0
}