package main

import (
	"log"
	"net/http"
	"os"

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

	r := mux.NewRouter()

	// Health check
	r.HandleFunc("/health", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		w.Write([]byte(`{"status":"ok"}`))
	}).Methods("GET")

	api := r.PathPrefix("/api").Subrouter()

	// Auth
	api.HandleFunc("/login", handlers.Login).Methods("POST")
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

	// Admin
	api.HandleFunc("/admin/db-size", handlers.GetDatabaseSize).Methods("GET")
	api.HandleFunc("/admin/store-sizes", handlers.GetStoreStorageSizes).Methods("GET")

	// Applications web (Flutter)
	r.HandleFunc("/downloads/{file}", func(w http.ResponseWriter, r *http.Request) {
		http.ServeFile(w, r, "downloads/"+mux.Vars(r)["file"])
	}).Methods("GET")
	r.PathPrefix("/admin/").Handler(http.StripPrefix("/admin/", http.FileServer(http.Dir("web-admin"))))
	r.HandleFunc("/admin", func(w http.ResponseWriter, r *http.Request) {
		http.Redirect(w, r, "/admin/", http.StatusMovedPermanently)
	}).Methods("GET")
	r.PathPrefix("/").Handler(http.StripPrefix("/", http.FileServer(http.Dir("web-app"))))

	// CORS
	c := cors.New(cors.Options{
		AllowedOrigins:   []string{"*"},
		AllowedMethods:   []string{"GET", "POST", "PATCH", "DELETE", "OPTIONS"},
		AllowedHeaders:   []string{"*"},
		AllowCredentials: false,
	})

	port := getEnv("PORT", "8080")
	log.Printf("Serveur démarré sur le port %s", port)
	log.Fatal(http.ListenAndServe(":"+port, c.Handler(r)))
}

func getEnv(key, fallback string) string {
	if value, ok := os.LookupEnv(key); ok {
		return value
	}
	return fallback
}