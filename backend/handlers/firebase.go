package handlers

// Synchronisation Firebase : le serveur délivre aux applications un « jeton
// personnalisé » Firebase pour leur boutique, et l'interrupteur de secours
// (Firebase ou MySQL) que toutes les applications consultent.

import (
	"crypto"
	"crypto/rand"
	"crypto/rsa"
	"crypto/sha256"
	"crypto/x509"
	"encoding/base64"
	"encoding/json"
	"encoding/pem"
	"errors"
	"log"
	"net/http"
	"os"
	"strings"
	"sync"
	"time"

	"gestboutique-backend/middleware"
)

type serviceAccount struct {
	ProjectID   string `json:"project_id"`
	ClientEmail string `json:"client_email"`
	PrivateKey  string `json:"private_key"`
	key         *rsa.PrivateKey
}

var (
	saOnce sync.Once
	saVal  *serviceAccount
	saErr  error
)

// FIREBASE_SERVICE_ACCOUNT : chemin du fichier JSON du compte de service
// (téléchargé depuis la console Firebase). À garder hors du dépôt git.
func loadServiceAccount() (*serviceAccount, error) {
	saOnce.Do(func() {
		path := strings.TrimSpace(os.Getenv("FIREBASE_SERVICE_ACCOUNT"))
		if path == "" {
			path = "/etc/gest-firebase.json"
		}
		raw, err := os.ReadFile(path)
		if err != nil {
			saErr = err
			return
		}
		var sa serviceAccount
		if err := json.Unmarshal(raw, &sa); err != nil {
			saErr = err
			return
		}
		block, _ := pem.Decode([]byte(sa.PrivateKey))
		if block == nil {
			saErr = errors.New("clé privée du compte de service illisible")
			return
		}
		parsed, err := x509.ParsePKCS8PrivateKey(block.Bytes)
		if err != nil {
			saErr = err
			return
		}
		k, ok := parsed.(*rsa.PrivateKey)
		if !ok {
			saErr = errors.New("clé privée du compte de service : RSA attendue")
			return
		}
		sa.key = k
		saVal = &sa
	})
	return saVal, saErr
}

func b64url(b []byte) string { return base64.RawURLEncoding.EncodeToString(b) }

// mintCustomToken signe (RS256) un jeton personnalisé Firebase Auth.
// L'application l'échange contre un jeton d'identification Firebase, dont la
// revendication storeId limite l'accès à sa seule boutique (règles Firestore).
func mintCustomToken(sa *serviceAccount, uid string, claims map[string]interface{}) (string, error) {
	now := time.Now().Unix()
	header, _ := json.Marshal(map[string]string{"alg": "RS256", "typ": "JWT"})
	payload, _ := json.Marshal(map[string]interface{}{
		"iss":    sa.ClientEmail,
		"sub":    sa.ClientEmail,
		"aud":    "https://identitytoolkit.googleapis.com/google.identity.identitytoolkit.v1.IdentityToolkit",
		"iat":    now,
		"exp":    now + 3600,
		"uid":    uid,
		"claims": claims,
	})
	signing := b64url(header) + "." + b64url(payload)
	sum := sha256.Sum256([]byte(signing))
	sig, err := rsa.SignPKCS1v15(rand.Reader, sa.key, crypto.SHA256, sum[:])
	if err != nil {
		return "", err
	}
	return signing + "." + b64url(sig), nil
}

// FirebaseToken : POST /api/firebase/token (authentifié).
func FirebaseToken(w http.ResponseWriter, r *http.Request) {
	c := middleware.ClaimsFrom(r)
	if c == nil || strings.TrimSpace(c.StoreID) == "" {
		respondError(w, http.StatusUnauthorized, "Authentification requise")
		return
	}
	sa, err := loadServiceAccount()
	if err != nil {
		log.Printf("[FIREBASE] compte de service indisponible: %v", err)
		respondError(w, http.StatusServiceUnavailable, "Firebase non configuré")
		return
	}
	// Un identifiant Firebase par boutique : tous ses appareils partagent les
	// mêmes données. Firebase limite uid à 128 caractères.
	uid := "store_" + c.StoreID
	if len(uid) > 128 {
		uid = uid[:128]
	}
	token, err := mintCustomToken(sa, uid, map[string]interface{}{
		"storeId": c.StoreID,
		"role":    c.Role,
	})
	if err != nil {
		respondError(w, http.StatusInternalServerError, "Erreur de signature")
		return
	}
	respondSuccess(w, map[string]interface{}{
		"customToken": token,
		"projectId":   sa.ProjectID,
		"storeId":     c.StoreID,
	})
}

// ─── Interrupteur de secours ─────────────────────────────────────────────
// Fichier SYNC_MODE_FILE (défaut /app/sync-mode) contenant « firebase » ou
// « mysql ». « mysql » force toutes les applications à synchroniser avec ce
// serveur (par ex. si Firebase bloque le projet).

func syncModeFile() string {
	if p := strings.TrimSpace(os.Getenv("SYNC_MODE_FILE")); p != "" {
		return p
	}
	return "/app/sync-mode"
}

func currentSyncMode() string {
	raw, err := os.ReadFile(syncModeFile())
	if err == nil && strings.TrimSpace(strings.ToLower(string(raw))) == "mysql" {
		return "mysql"
	}
	return "firebase"
}

// GetSyncMode : GET /api/sync-mode (authentifié).
func GetSyncMode(w http.ResponseWriter, r *http.Request) {
	respondSuccess(w, map[string]string{"mode": currentSyncMode()})
}

// SetSyncMode : POST /api/admin/sync-mode {"mode":"firebase"|"mysql"} (admin).
func SetSyncMode(w http.ResponseWriter, r *http.Request) {
	var body struct {
		Mode string `json:"mode"`
	}
	if !decodeJSON(w, r, &body) {
		return
	}
	mode := strings.ToLower(strings.TrimSpace(body.Mode))
	if mode != "firebase" && mode != "mysql" {
		respondError(w, http.StatusBadRequest, "mode attendu : firebase ou mysql")
		return
	}
	if err := os.WriteFile(syncModeFile(), []byte(mode+"\n"), 0644); err != nil {
		respondError(w, http.StatusInternalServerError, err.Error())
		return
	}
	log.Printf("[SYNC] mode de synchronisation -> %s", mode)
	respondSuccess(w, map[string]string{"mode": mode})
}
