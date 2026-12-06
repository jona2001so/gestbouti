package main

import (
	"context"
	"crypto/subtle"
	"errors"
	"log"
	"net/http"
	"os"
	"os/signal"
	"path/filepath"
	"runtime"
	"runtime/debug"
	"strings"
	"syscall"
	"time"

	"gestboutique-backend/database"
	"gestboutique-backend/handlers"
	"gestboutique-backend/middleware"

	"github.com/gorilla/mux"
	"github.com/rs/cors"
)

func main() {
	database.Init()
	defer database.DB.Close()
	middleware.Init()

	log.Printf("[ADMIN] Email de récupération de l'administration: %s", handlers.AdminRecoveryEmail())

	r := mux.NewRouter()

	// Health check
	r.HandleFunc("/health", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		w.Write([]byte(`{"status":"ok"}`))
	}).Methods("GET")

	api := r.PathPrefix("/api").Subrouter()

	// Authentification obligatoire sur toutes les routes /api, sauf les
	// chemins publics listés dans middleware (login, vérification, licences…).
	api.Use(middleware.RequireAuth)

	// Auth
	api.HandleFunc("/login", handlers.Login).Methods("POST")
	api.HandleFunc("/logout", handlers.Logout).Methods("POST")
	api.HandleFunc("/account/recover", handlers.RecoverAccount).Methods("POST")
	api.HandleFunc("/admin/login", handlers.AdminLogin).Methods("POST")
	api.HandleFunc("/check-unique", handlers.CheckUnique).Methods("GET")

	// Email verification
	api.HandleFunc("/auth/send-verification", handlers.SendVerification).Methods("POST")
	api.HandleFunc("/auth/verify-email", handlers.VerifyEmail).Methods("POST")
	api.HandleFunc("/auth/resend-code", handlers.ResendCode).Methods("POST")

	// Password reset
	api.HandleFunc("/auth/forgot-password", handlers.ForgotPassword).Methods("POST")
	api.HandleFunc("/auth/reset-password", handlers.ResetPassword).Methods("POST")
	api.HandleFunc("/auth/change-password", handlers.ChangePassword).Methods("POST")
	api.HandleFunc("/auth/change-login", handlers.ChangeLogin).Methods("POST")

	// Stores
	api.HandleFunc("/stores", handlers.GetStores).Methods("GET")
	api.HandleFunc("/stores", handlers.CreateStore).Methods("POST")
	api.HandleFunc("/stores/{id}", handlers.GetStore).Methods("GET")
	api.HandleFunc("/stores/{id}", handlers.UpdateStore).Methods("PATCH")
	api.HandleFunc("/stores/{id}", handlers.DeleteStore).Methods("DELETE")

	// Categories
	api.HandleFunc("/stores/{storeId}/categories", handlers.GetCategories).Methods("GET")
	api.HandleFunc("/categories", handlers.CreateCategory).Methods("POST")
	api.HandleFunc("/categories/{id}", handlers.UpdateCategory).Methods("PATCH")
	api.HandleFunc("/categories/{id}", handlers.DeleteCategory).Methods("DELETE")

	// Clients
	api.HandleFunc("/stores/{storeId}/clients", handlers.GetClients).Methods("GET")
	api.HandleFunc("/clients", handlers.CreateClient).Methods("POST")
	api.HandleFunc("/clients/{id}", handlers.UpdateClient).Methods("PATCH")
	api.HandleFunc("/clients/{id}", handlers.DeleteClient).Methods("DELETE")

	// Products
	api.HandleFunc("/stores/{storeId}/products", handlers.GetProducts).Methods("GET")
	api.HandleFunc("/products", handlers.CreateProduct).Methods("POST")
	api.HandleFunc("/products/{id}", handlers.UpdateProduct).Methods("PATCH")
	api.HandleFunc("/products/{id}", handlers.DeleteProduct).Methods("DELETE")

	// Stock Movements
	api.HandleFunc("/stores/{storeId}/stock_movements", handlers.GetStockMovements).Methods("GET")
	api.HandleFunc("/stock_movements", handlers.CreateStockMovement).Methods("POST")

	// Orders
	api.HandleFunc("/stores/{storeId}/orders", handlers.GetOrders).Methods("GET")
	api.HandleFunc("/orders", handlers.CreateOrder).Methods("POST")
	api.HandleFunc("/orders/{id}", handlers.UpdateOrder).Methods("PATCH")
	api.HandleFunc("/orders/{id}", handlers.DeleteOrder).Methods("DELETE")
	api.HandleFunc("/orders/{id}/status", handlers.UpdateOrderStatus).Methods("PATCH")

	// Order Items
	api.HandleFunc("/stores/{storeId}/order_items", handlers.GetOrderItems).Methods("GET")
	api.HandleFunc("/order_items", handlers.CreateOrderItem).Methods("POST")
	api.HandleFunc("/order_items/{id}", handlers.UpdateOrderItem).Methods("PATCH")
	api.HandleFunc("/order_items/{id}", handlers.DeleteOrderItem).Methods("DELETE")

	// Settings
	api.HandleFunc("/stores/{storeId}/settings", handlers.GetSettings).Methods("GET")
	api.HandleFunc("/settings", handlers.UpsertSettings).Methods("POST")

	// Subscriptions
	api.HandleFunc("/stores/{storeId}/subscription", handlers.GetSubscription).Methods("GET")
	api.HandleFunc("/subscription", handlers.UpsertSubscription).Methods("POST")
	api.HandleFunc("/subscription/activate-payment", handlers.ActivatePaidSubscription).Methods("POST")
	api.HandleFunc("/subscription/redeem-code", handlers.RedeemActivationCode).Methods("POST")

	// Secretaries
	api.HandleFunc("/stores/{storeId}/secretaries", handlers.GetSecretaries).Methods("GET")
	api.HandleFunc("/secretaries", handlers.CreateSecretary).Methods("POST")
	api.HandleFunc("/secretaries/{id}", handlers.UpdateSecretary).Methods("PATCH")
	api.HandleFunc("/secretaries/{id}", handlers.DeleteSecretary).Methods("DELETE")

	// Reports
	api.HandleFunc("/stores/{storeId}/reports", handlers.GetReports).Methods("GET")
	api.HandleFunc("/reports", handlers.CreateReport).Methods("POST")

	// Payment Records
	api.HandleFunc("/stores/{storeId}/payment_records", handlers.GetPaymentRecords).Methods("GET")
	api.HandleFunc("/payment_records", handlers.CreatePaymentRecord).Methods("POST")
	api.HandleFunc("/payment_records/{id}", handlers.UpdatePaymentRecord).Methods("PATCH")
	api.HandleFunc("/payment_records/{id}", handlers.DeletePaymentRecord).Methods("DELETE")

	// License & Heartbeat
	api.HandleFunc("/heartbeat", handlers.Heartbeat).Methods("POST")
	api.HandleFunc("/register", handlers.RegisterLicense).Methods("POST")
	api.HandleFunc("/license/activate", handlers.ActivateLicense).Methods("POST")
	api.HandleFunc("/license/verify", handlers.VerifyLicense).Methods("POST")
	api.HandleFunc("/license/offline-activate", handlers.OfflineActivate).Methods("POST")

	// Admin API (protégée par authentification Basic de l'administration)
	api.Handle("/admin/db-size", adminProtected(http.HandlerFunc(handlers.GetDatabaseSize))).Methods("GET")
	api.Handle("/admin/store-sizes", adminProtected(http.HandlerFunc(handlers.GetStoreStorageSizes))).Methods("GET")
	api.Handle("/admin/overview", adminProtected(http.HandlerFunc(handlers.GetAdminOverview))).Methods("GET")
	// Synchronisation Firebase (jeton) + interrupteur de secours Firebase/MySQL
	api.HandleFunc("/firebase/token", handlers.FirebaseToken).Methods("POST")
	api.HandleFunc("/sync-mode", handlers.GetSyncMode).Methods("GET")
	api.Handle("/admin/sync-mode", adminProtected(http.HandlerFunc(handlers.SetSyncMode))).Methods("POST")
	api.Handle("/admin/metrics", protectedMetrics(http.HandlerFunc(handlers.GetSystemMetrics))).Methods("GET", "POST")

	// Downloads
	r.HandleFunc("/downloads/{file}", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Disposition", "attachment; filename=\""+mux.Vars(r)["file"]+"\"")
		http.ServeFile(w, r, "downloads/"+mux.Vars(r)["file"])
	}).Methods("GET", "HEAD")

	// Admin panel at /admin/ (le panneau gère sa propre connexion ; l'API
	// /api/admin/* reste protégée par jeton).
	adminFS := http.FileServer(http.Dir("web-admin"))
	r.PathPrefix("/admin/").Handler(http.StripPrefix("/admin/", http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Cache-Control", "no-cache, no-store, must-revalidate")
		adminFS.ServeHTTP(w, r)
	})))
	r.HandleFunc("/admin", func(w http.ResponseWriter, r *http.Request) {
		http.Redirect(w, r, "/admin/", http.StatusFound)
	}).Methods("GET")

	// Client web app at /app/
	r.PathPrefix("/app/").Handler(http.StripPrefix("/app/", http.FileServer(http.Dir("web-app"))))

	// Client web app (served at root with caching)
	r.PathPrefix("/").HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		path := "web-app" + r.URL.Path
		if r.URL.Path == "/" {
			path = "web-app/index.html"
		}
		// Ne jamais lister un répertoire : on sert le fichier uniquement, sinon
		// on retombe sur l'index SPA.
		if info, err := os.Stat(path); err == nil && !info.IsDir() {
			// Seuls les assets sous assets/ ont des noms versionnés (hash) :
			// on peut les mettre en cache immutable. Les fichiers d'entrée
			// (main.dart.js, flutter_bootstrap.js, service worker, index.html)
			// changent à chaque build -> no-cache pour que les mises à jour
			// arrivent aux utilisateurs.
			ext := strings.ToLower(filepath.Ext(path))
			isHashedAsset := strings.HasPrefix(path, "web-app/assets/") &&
				(ext == ".js" || ext == ".wasm" || ext == ".css" ||
					ext == ".ttf" || ext == ".otf" || ext == ".png" || ext == ".json")
			if isHashedAsset {
				w.Header().Set("Cache-Control", "public, max-age=31536000, immutable")
			} else {
				w.Header().Set("Cache-Control", "no-cache")
			}
			http.ServeFile(w, r, path)
			return
		}
		http.ServeFile(w, r, "web-app/index.html")
	})

	// CORS
	c := cors.New(cors.Options{
		AllowedOrigins:   allowedOrigins(),
		AllowedMethods:   []string{"GET", "POST", "PATCH", "DELETE", "OPTIONS"},
		AllowedHeaders:   []string{"Content-Type", "Authorization", "Accept", "X-Requested-With"},
		AllowCredentials: false,
		MaxAge:           86400,
	})

	port := getEnv("PORT", "8080")
	handler := recoverMiddleware(securityHeaders(c.Handler(r)))

	srv := &http.Server{
		Addr:              ":" + port,
		Handler:           handler,
		ReadHeaderTimeout: 15 * time.Second, // anti slowloris
		ReadTimeout:       45 * time.Second,
		WriteTimeout:      60 * time.Second,
		IdleTimeout:       90 * time.Second,
		MaxHeaderBytes:    1 << 20,
	}

	// Arrêt propre sur SIGINT/SIGTERM : on laisse finir les requêtes en cours
	// et on ferme le serveur proprement (évite connexions coupées / fuites).
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	go func() {
		log.Printf("Serveur démarré sur le port %s", port)
		if err := srv.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
			log.Fatalf("Erreur serveur: %v", err)
		}
	}()

	// Chien de garde mémoire : restitue à l'OS la mémoire du tas devenue
	// inactive, pour éviter une empreinte RAM qui grimpe sans fin.
	go memoryWatchdog()

	<-ctx.Done()
	log.Println("Arrêt du serveur (graceful shutdown)...")
	shutdownCtx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	if err := srv.Shutdown(shutdownCtx); err != nil {
		log.Printf("Arrêt forcé: %v", err)
	}
	log.Println("Serveur arrêté proprement")
}

// memoryWatchdog force périodiquement la restitution de la mémoire Go
// inactive à l'OS (runtime/debug.FreeOSMemory) lorsque le tas réservé est
// nettement supérieur au nécessaire. Empêche les fuites apparentes de RAM.
func memoryWatchdog() {
	ticker := time.NewTicker(2 * time.Minute)
	defer ticker.Stop()
	for range ticker.C {
		var m runtime.MemStats
		runtime.ReadMemStats(&m)
		// Restitue seulement si au moins 64 Mo de tas sont inutilisés.
		if m.HeapIdle > 64<<20 {
			debug.FreeOSMemory()
		}
	}
}

// recoverMiddleware évite qu'un panic dans un handler ne fasse tomber tout
// le serveur : on journalise la pile et on répond 500.
func recoverMiddleware(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		defer func() {
			if rec := recover(); rec != nil {
				log.Printf("[PANIC] %s %s: %v\n%s", r.Method, r.URL.Path, rec, debug.Stack())
				w.Header().Set("Content-Type", "application/json")
				w.WriteHeader(http.StatusInternalServerError)
				_, _ = w.Write([]byte(`{"success":false,"message":"Erreur interne"}`))
			}
		}()
		next.ServeHTTP(w, r)
	})
}

// contentSecurityPolicy restreint les sources de contenu pour l'app web.
// Les directives 'unsafe-inline'/'unsafe-eval'/'wasm-unsafe-eval' sont
// nécessaires au runtime Flutter Web (CanvasKit, bootstrap).
const contentSecurityPolicy = "default-src 'self'; " +
	"script-src 'self' 'unsafe-inline' 'unsafe-eval' 'wasm-unsafe-eval' blob: https://www.gstatic.com; " +
	"worker-src 'self' blob: https://www.gstatic.com; " +
	"style-src 'self' 'unsafe-inline' https://fonts.googleapis.com; " +
	"img-src 'self' data: blob: https: http:; " +
	"font-src 'self' data: https://fonts.gstatic.com; " +
	"connect-src 'self' https: http: wss: ws: blob:; " +
	"media-src 'self' blob: data:; " +
	"object-src 'none'; base-uri 'self'; frame-ancestors 'none'; form-action 'self';"

// securityHeaders ajoute les en-têtes de sécurité recommandés à toutes les
// réponses (web : anti-clickjacking, anti-MIME-sniffing, CSP, HSTS, etc.).
func securityHeaders(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		h := w.Header()
		h.Set("X-Content-Type-Options", "nosniff")
		h.Set("X-Frame-Options", "DENY")
		h.Set("Content-Security-Policy", contentSecurityPolicy)
		h.Set("Referrer-Policy", "strict-origin-when-cross-origin")
		h.Set("Permissions-Policy", "bluetooth=(self), usb=(self), serial=(self), hid=(self), camera=(self), microphone=(), geolocation=(self), payment=(self)")
		h.Set("Strict-Transport-Security", "max-age=31536000; includeSubDomains")
		h.Set("Cross-Origin-Opener-Policy", "same-origin")
		h.Set("Cross-Origin-Resource-Policy", "same-origin")
		h.Set("X-XSS-Protection", "0")
		next.ServeHTTP(w, r)
	})
}

// protectedMetrics protège les métriques : accepte l'authentification
// administrateur OU un jeton serveur partagé (en-tête X-Server-Token, défini
// par la variable d'environnement SERVER_STATS_TOKEN).
func protectedMetrics(next http.Handler) http.Handler {
	admin := adminProtected(next)
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if tok := os.Getenv("SERVER_STATS_TOKEN"); tok != "" {
			if subtle.ConstantTimeCompare([]byte(r.Header.Get("X-Server-Token")), []byte(tok)) == 1 {
				next.ServeHTTP(w, r)
				return
			}
		}
		admin.ServeHTTP(w, r)
	})
}

// adminProtected protège le panneau d'administration et son API. Accepte
// soit un jeton Bearer app_admin valide, soit une authentification HTTP Basic
// avec les identifiants administrateur.
func adminProtected(next http.Handler) http.Handler {
	login := handlers.AdminLoginValue()
	pass := handlers.AdminPasswordValue()
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		// 1) Jeton Bearer (rôle app_admin)
		authz := r.Header.Get("Authorization")
		if len(authz) > 7 && strings.EqualFold(authz[:7], "Bearer ") {
			if c, ok := middleware.ValidateToken(authz[7:]); ok && c.Role == middleware.RoleAppAdmin {
				next.ServeHTTP(w, r)
				return
			}
		}
		// 2) Authentification Basic (login/mot de passe administrateur)
		if user, pwd, ok := r.BasicAuth(); ok && pass != "" &&
			subtle.ConstantTimeCompare([]byte(user), []byte(login)) == 1 &&
			subtle.ConstantTimeCompare([]byte(pwd), []byte(pass)) == 1 {
			next.ServeHTTP(w, r)
			return
		}
		w.Header().Set("WWW-Authenticate", `Basic realm="GestBoutique Admin", charset="UTF-8"`)
		http.Error(w, "Authentification administrateur requise", http.StatusUnauthorized)
	})
}

// allowedOrigins lit ALLOWED_ORIGINS (liste séparée par des virgules).
// Par défaut "*" (sans credentials) pour ne pas casser les clients existants.
func allowedOrigins() []string {
	raw := strings.TrimSpace(os.Getenv("ALLOWED_ORIGINS"))
	if raw == "" {
		return []string{"*"}
	}
	parts := strings.Split(raw, ",")
	out := make([]string, 0, len(parts))
	for _, p := range parts {
		if p = strings.TrimSpace(p); p != "" {
			out = append(out, p)
		}
	}
	if len(out) == 0 {
		return []string{"*"}
	}
	return out
}

func getEnv(key, fallback string) string {
	if value, ok := os.LookupEnv(key); ok {
		return value
	}
	return fallback
}
