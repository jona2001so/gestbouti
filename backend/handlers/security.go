package handlers

import (
	"crypto/subtle"
	"encoding/json"
	"log"
	"net"
	"net/http"
	"os"
	"strings"
	"sync"
	"time"

	"gestboutique-backend/database"
	"gestboutique-backend/middleware"
	"gestboutique-backend/models"
)

const maxBodyBytes = 1 << 20 // 1 Mo

// Identifiants par défaut de l'administration. Ils peuvent être surchargés
// par les variables d'environnement ADMIN_LOGIN / ADMIN_PASSWORD / ADMIN_EMAIL.
const (
	DefaultAdminLogin    = "sossamj08@gmail.com"
	DefaultAdminPassword = "" // obligatoire : variable d'environnement ADMIN_PASSWORD
	DefaultAdminEmail    = "sossamj08@gmail.com"
)

// AdminLoginValue / AdminPasswordValue renvoient les identifiants admin
// effectifs (variable d'environnement sinon valeur par défaut).
func AdminLoginValue() string {
	if v := strings.TrimSpace(os.Getenv("ADMIN_LOGIN")); v != "" {
		return v
	}
	return DefaultAdminLogin
}

func AdminPasswordValue() string {
	if v := os.Getenv("ADMIN_PASSWORD"); v != "" {
		return v
	}
	return DefaultAdminPassword
}

// AdminRecoveryEmail expose l'email de récupération de l'administration.
func AdminRecoveryEmail() string {
	if v := strings.TrimSpace(os.Getenv("ADMIN_EMAIL")); v != "" {
		return v
	}
	return DefaultAdminEmail
}

// ─── Validation de corps JSON avec limite de taille ───────

func decodeJSON(w http.ResponseWriter, r *http.Request, v interface{}) bool {
	r.Body = http.MaxBytesReader(w, r.Body, maxBodyBytes)
	dec := json.NewDecoder(r.Body)
	dec.UseNumber()
	if err := dec.Decode(v); err != nil {
		respondError(w, http.StatusBadRequest, "Données invalides")
		return false
	}
	return true
}

// ─── Anti force-brute (rate limiting en mémoire) ──────────

type rateLimiter struct {
	mu     sync.Mutex
	hits   map[string][]time.Time
	max    int
	window time.Duration
}

func newRateLimiter(max int, window time.Duration) *rateLimiter {
	return &rateLimiter{
		hits:   make(map[string][]time.Time),
		max:    max,
		window: window,
	}
}

func (l *rateLimiter) allow(key string) bool {
	l.mu.Lock()
	defer l.mu.Unlock()
	now := time.Now()
	cutoff := now.Add(-l.window)

	recent := l.hits[key][:0]
	for _, t := range l.hits[key] {
		if t.After(cutoff) {
			recent = append(recent, t)
		}
	}
	l.hits[key] = recent

	if len(recent) >= l.max {
		return false
	}
	l.hits[key] = append(l.hits[key], now)
	return true
}

var (
	loginLimiter      = newRateLimiter(10, time.Minute)
	recoverLimiter    = newRateLimiter(5, time.Minute)
	signupLimiter     = newRateLimiter(5, time.Minute)
	uniqueLimiter     = newRateLimiter(30, time.Minute)
	adminLoginLimiter = newRateLimiter(5, time.Minute)
)

func clientIP(r *http.Request) string {
	if xff := r.Header.Get("X-Forwarded-For"); xff != "" {
		parts := strings.Split(xff, ",")
		if len(parts) > 0 {
			return strings.TrimSpace(parts[0])
		}
	}
	host, _, err := net.SplitHostPort(r.RemoteAddr)
	if err != nil {
		return r.RemoteAddr
	}
	return host
}

// ─── Normalisation des colonnes (anti injection SQL) ──────

// columnAlias mappe les clés camelCase envoyées par le client
// vers les vrais noms de colonnes (snake_case) en base.
var columnAlias = map[string]string{
	"storeId":               "store_id",
	"displayId":             "display_id",
	"adminLogin":            "admin_login",
	"backupEnabled":         "backup_enabled",
	"totalOrders":           "total_orders",
	"totalRevenue":          "total_revenue",
	"lastActivityAt":        "last_activity_at",
	"createdAt":             "created_at",
	"updatedAt":             "updated_at",
	"costPrice":             "cost_price",
	"categoryId":            "category_id",
	"stockQuantity":         "stock_quantity",
	"detailStock":           "detail_stock",
	"minStock":              "min_stock",
	"imagePath":             "image_path",
	"isActive":              "is_active",
	"discountTiers":         "discount_tiers",
	"packageTiers":          "package_tiers",
	"manualDiscountMax":     "manual_discount_max",
	"fixedDiscount":         "fixed_discount",
	"packagesCount":         "packages_count",
	"productId":             "product_id",
	"productName":           "product_name",
	"unitPrice":             "unit_price",
	"totalPrice":            "total_price",
	"previousStock":         "previous_stock",
	"newStock":              "new_stock",
	"userId":                "user_id",
	"orderNumber":           "order_number",
	"totalProfit":           "total_profit",
	"paymentMethod":         "payment_method",
	"customerName":          "customer_name",
	"customerId":            "customer_id",
	"sellerName":            "seller_name",
	"orderId":               "order_id",
	"paymentStatus":         "payment_status",
	"amountPaid":            "amount_paid",
	"companyName":           "company_name",
	"isDarkMode":            "is_dark_mode",
	"logoBase64":            "logo_base64",
	"smtpEmail":             "smtp_email",
	"smtpPassword":          "smtp_password",
	"smtpHost":              "smtp_host",
	"smtpPort":              "smtp_port",
	"invoiceType":           "invoice_type",
	"ticketWidth":           "ticket_width",
	"ticketComment":         "ticket_comment",
	"autoPrint":             "auto_print",
	"printerMacAddress":     "printer_mac_address",
	"printerName":           "printer_name",
	"planType":              "plan_type",
	"isAnnual":              "is_annual",
	"startDate":             "start_date",
	"expiryDate":            "expiry_date",
	"lastPaymentDate":       "last_payment_date",
	"extraSecretariesCount": "extra_secretaries_count",
	"autoRenew":             "auto_renew",
	"reportKey":             "report_key",
	"canViewDashboard":      "can_view_dashboard",
	"canManageProducts":     "can_manage_products",
	"canManageClients":      "can_manage_clients",
	"canManageOrders":       "can_manage_orders",
	"canManagePos":          "can_manage_pos",
	"canManageStock":        "can_manage_stock",
	"canViewReports":        "can_view_reports",
	"canViewHistory":        "can_view_history",
	"canManageSettings":     "can_manage_settings",
	"canManageSecretaries":  "can_manage_secretaries",
	"sellByPackage":         "sell_by_package",
	"token":                 "token",
	"language":              "language",
	"password":              "password",
	"name":                  "name",
	"role":                  "role",
	"email":                 "email",
	"phone":                 "phone",
	"address":               "address",
	"balance":               "balance",
	"barcode":               "barcode",
	"price":                 "price",
	"quantity":              "quantity",
	"type":                  "type",
	"reason":                "reason",
	"reference":             "reference",
	"data":                  "data",
	"icon":                  "icon",
	"color":                 "color",
	"description":           "description",
	"login":                 "login",
	"configured":            "configured",
	"isTrial":               "is_trial",
}

// columnToCamel est l'inverse de columnAlias : il mappe les noms de colonnes
// snake_case vers les clés camelCase attendues par le client.
var columnToCamel = func() map[string]string {
	m := make(map[string]string, len(columnAlias))
	for k, v := range columnAlias {
		m[v] = k
	}
	return m
}()

// tableColumns liste les colonnes autorisées (snake_case) pour chaque table.
var tableColumns = map[string]map[string]bool{
	"stores": {
		"id": true, "store_id": true, "display_id": true, "name": true,
		"admin_login": true, "email": true, "phone": true, "backup_enabled": true,
		"total_orders": true, "total_revenue": true, "last_activity_at": true,
		"configured": true, "created_at": true, "updated_at": true,
	},
	"categories": {
		"id": true, "store_id": true, "name": true, "description": true,
		"color": true, "icon": true, "created_at": true, "updated_at": true,
	},
	"clients": {
		"id": true, "store_id": true, "name": true, "phone": true, "email": true,
		"address": true, "balance": true, "created_at": true, "updated_at": true,
	},
	"products": {
		"id": true, "store_id": true, "name": true, "description": true,
		"barcode": true, "price": true, "cost_price": true, "category_id": true,
		"stock_quantity": true, "detail_stock": true, "min_stock": true,
		"image_path": true, "is_active": true, "discount_tiers": true,
		"package_tiers": true, "manual_discount_max": true, "fixed_discount": true,
		"packages_count": true, "created_at": true, "updated_at": true,
	},
	"stock_movements": {
		"id": true, "store_id": true, "product_id": true, "type": true,
		"quantity": true, "previous_stock": true, "new_stock": true,
		"reason": true, "reference": true, "user_id": true,
		"created_at": true, "updated_at": true,
	},
	"orders": {
		"id": true, "store_id": true, "order_number": true, "status": true,
		"subtotal": true, "tax": true, "discount": true, "total": true,
		"total_profit": true, "payment_method": true, "customer_name": true,
		"customer_id": true, "seller_name": true, "payment_status": true,
		"amount_paid": true, "created_at": true, "updated_at": true,
	},
	"order_items": {
		"id": true, "store_id": true, "order_id": true, "product_id": true,
		"product_name": true, "quantity": true, "unit_price": true,
		"total_price": true, "cost_price": true, "sell_by_package": true,
		"created_at": true, "updated_at": true,
	},
	"secretaries": {
		"id": true, "store_id": true, "name": true, "login": true,
		"password": true, "email": true, "role": true,
		"can_view_dashboard": true, "can_manage_products": true,
		"can_manage_clients": true, "can_manage_orders": true,
		"can_manage_pos": true, "can_manage_stock": true,
		"can_view_reports": true, "can_view_history": true,
		"can_manage_settings": true,
		"can_manage_secretaries": true, "created_at": true, "updated_at": true,
	},
	"reports": {
		"id": true, "store_id": true, "report_key": true, "data": true,
		"created_at": true, "updated_at": true,
	},
	"payment_records": {
		"id": true, "store_id": true, "order_id": true, "amount": true,
		"type": true, "created_at": true, "updated_at": true,
	},
	"settings": {
		"id": true, "store_id": true, "company_name": true, "is_dark_mode": true,
		"logo_base64": true, "smtp_email": true, "smtp_password": true,
		"smtp_host": true, "smtp_port": true, "invoice_type": true,
		"ticket_width": true, "ticket_comment": true, "auto_print": true,
		"printer_mac_address": true, "printer_name": true, "created_at": true, "updated_at": true,
	},
}

// canonicalize transforme un payload client en map de colonnes réelles,
// ne conserve que les colonnes autorisées pour la table (anti injection SQL)
// et convertit les timestamps en epoch ms en DATETIME MySQL.
func canonicalize(table string, data map[string]interface{}) map[string]interface{} {
	allowed, ok := tableColumns[table]
	if !ok {
		return nil
	}
	out := make(map[string]interface{})
	for k, v := range data {
		col := k
		if a, ok := columnAlias[k]; ok {
			col = a
		}
		if !allowed[col] {
			continue
		}
		out[col] = normalizeValue(col, v)
	}
	return out
}

func normalizeValue(col string, v interface{}) interface{} {
	if num, ok := v.(json.Number); ok {
		if f, err := num.Float64(); err == nil {
			v = f
		} else {
			v = num.String()
		}
	}
	switch col {
	case "created_at", "updated_at", "start_date", "expiry_date", "last_payment_date":
		if ms, ok := v.(float64); ok {
			return time.UnixMilli(int64(ms)).Format("2006-01-02 15:04:05")
		}
		if s, ok := v.(string); ok {
			if t, err := time.Parse(time.RFC3339, s); err == nil {
				return t.Format("2006-01-02 15:04:05")
			}
			return s
		}
	}
	return v
}

func itemStoreID(table, id string) string {
	var storeID string
	err := database.DB.QueryRow("SELECT store_id FROM "+table+" WHERE id = ?", id).Scan(&storeID)
	if err != nil {
		return ""
	}
	return storeID
}

// ─── Login administrateur du panneau ─────────────────────

func AdminLogin(w http.ResponseWriter, r *http.Request) {
	// Limite les tentatives de connexion à l'administration (anti brute-force).
	if !adminLoginLimiter.allow(clientIP(r)) {
		respondError(w, http.StatusTooManyRequests, "Trop de tentatives. Patientez quelques minutes.")
		return
	}

	login := AdminLoginValue()
	pass := AdminPasswordValue()

	var req models.LoginRequest
	if !decodeJSON(w, r, &req) {
		return
	}

	if pass == "" {
		log.Printf("[ADMIN-LOGIN] ADMIN_PASSWORD non défini : connexion admin désactivée")
		respondError(w, http.StatusServiceUnavailable, "Administration non configurée")
		return
	}

	okLogin := subtle.ConstantTimeCompare([]byte(strings.TrimSpace(req.Login)), []byte(login)) == 1
	okPass := subtle.ConstantTimeCompare([]byte(req.Password), []byte(pass)) == 1
	if !okLogin || !okPass {
		log.Printf("[ADMIN-LOGIN] Échec depuis %s (login=%q)", clientIP(r), strings.TrimSpace(req.Login))
		respondError(w, http.StatusUnauthorized, "Identifiants incorrects")
		return
	}

	log.Printf("[ADMIN-LOGIN] Succès depuis %s", clientIP(r))
	token, err := middleware.GenerateToken("", middleware.RoleAppAdmin, login)
	if err != nil {
		respondError(w, http.StatusInternalServerError, "Erreur serveur")
		return
	}
	respondSuccess(w, map[string]interface{}{
		"token": token,
		"role":  middleware.RoleAppAdmin,
	})
}

// ─── Vérification d'unicité (inscription) ─────────────────

// GET /api/check-unique?field=adminLogin|name|displayId|secretaryLogin&value=...
func CheckUnique(w http.ResponseWriter, r *http.Request) {
	field := r.URL.Query().Get("field")
	value := strings.TrimSpace(r.URL.Query().Get("value"))
	if value == "" {
		respondError(w, http.StatusBadRequest, "Valeur requise")
		return
	}
	if !uniqueLimiter.allow(clientIP(r)) {
		respondError(w, http.StatusTooManyRequests, "Trop de requêtes")
		return
	}

	var count int
	var query string
	switch field {
	case "adminLogin":
		query = "SELECT COUNT(*) FROM stores WHERE admin_login = ?"
	case "name":
		query = "SELECT COUNT(*) FROM stores WHERE name = ?"
	case "displayId":
		query = "SELECT COUNT(*) FROM stores WHERE display_id = ?"
	case "secretaryLogin":
		query = "SELECT COUNT(*) FROM secretaries WHERE login = ?"
	case "email":
		query = "SELECT COUNT(*) FROM stores WHERE email = ?"
	default:
		respondError(w, http.StatusBadRequest, "Champ invalide")
		return
	}

	err := database.DB.QueryRow(query, value).Scan(&count)
	if err != nil {
		respondError(w, http.StatusInternalServerError, "Erreur serveur")
		return
	}
	respondSuccess(w, map[string]interface{}{"unique": count == 0})
}

func requireStore(w http.ResponseWriter, r *http.Request, storeID string) bool {
	if !middleware.CanAccessStore(r, storeID) {
		respondError(w, http.StatusForbidden, "Accès refusé")
		return false
	}
	return true
}

func requireAppAdmin(w http.ResponseWriter, r *http.Request) bool {
	c := middleware.ClaimsFrom(r)
	if c == nil || c.Role != middleware.RoleAppAdmin {
		respondError(w, http.StatusForbidden, "Accès réservé à l'administration")
		return false
	}
	return true
}