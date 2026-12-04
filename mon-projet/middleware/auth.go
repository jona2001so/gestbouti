package middleware

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"errors"
	"fmt"
	"log"
	"net/http"
	"os"
	"strings"
	"time"

	"github.com/golang-jwt/jwt/v5"
)

const (
	TokenLifetime = 30 * 24 * time.Hour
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