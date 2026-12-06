package handlers

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"database/sql"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"log"
	"net/http"
	"strconv"
	"strings"
	"time"

	"gestboutique-backend/database"
	"gestboutique-backend/middleware"
	"gestboutique-backend/models"

	"github.com/google/uuid"
	"golang.org/x/crypto/bcrypt"
	"github.com/gorilla/mux"
)

func hashPassword(password string) string {
	bytes, err := bcrypt.GenerateFromPassword([]byte(password), 14)
	if err != nil {
		log.Println("Erreur hash:", err)
		return password
	}
	return string(bytes)
}

func checkPassword(password, hash string) bool {
	if strings.HasPrefix(hash, "$2a$") || strings.HasPrefix(hash, "$2b$") {
		err := bcrypt.CompareHashAndPassword([]byte(hash), []byte(password))
		return err == nil
	}
	return password == hash
}

func respond(w http.ResponseWriter, status int, data interface{}) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	json.NewEncoder(w).Encode(data)
}

func respondError(w http.ResponseWriter, status int, message string) {
	respond(w, status, models.APIResponse{Success: false, Message: message})
}

func respondSuccess(w http.ResponseWriter, data interface{}) {
	respond(w, http.StatusOK, models.APIResponse{Success: true, Data: data})
}

// ─── Stores ─────────────────────────────────────────────

func GetStores(w http.ResponseWriter, r *http.Request) {
	rows, err := database.DB.Query("SELECT id, display_id, name, admin_login, email, COALESCE(phone, ''), backup_enabled, total_orders, total_revenue, last_activity_at, created_at FROM stores ORDER BY created_at DESC")
	if err != nil {
		respondError(w, http.StatusInternalServerError, err.Error())
		return
	}
	defer rows.Close()

	stores := make([]models.Store, 0)
	for rows.Next() {
		var s models.Store
		err := rows.Scan(&s.ID, &s.DisplayID, &s.Name, &s.AdminLogin, &s.Email, &s.Phone, &s.BackupEnabled, &s.TotalOrders, &s.TotalRevenue, &s.LastActivityAt, &s.CreatedAt)
		if err != nil {
			log.Printf("[STORES] scan err: %v", err)
			continue
		}
		stores = append(stores, s)
	}
	if err := rows.Err(); err != nil {
		log.Printf("[STORES] rows err: %v", err)
	}
	log.Printf("[STORES] %d boutiques renvoyées", len(stores))
	respondSuccess(w, stores)
}

func GetStore(w http.ResponseWriter, r *http.Request) {
	id := mux.Vars(r)["id"]
	var s models.Store
	err := database.DB.QueryRow("SELECT id, display_id, name, admin_login, email, COALESCE(phone, ''), backup_enabled, total_orders, total_revenue, last_activity_at, created_at FROM stores WHERE id = ?", id).
		Scan(&s.ID, &s.DisplayID, &s.Name, &s.AdminLogin, &s.Email, &s.Phone, &s.BackupEnabled, &s.TotalOrders, &s.TotalRevenue, &s.LastActivityAt, &s.CreatedAt)
	if err == sql.ErrNoRows {
		respondError(w, http.StatusNotFound, "Boutique non trouvée")
		return
	}
	if err != nil {
		respondError(w, http.StatusInternalServerError, err.Error())
		return
	}
	respondSuccess(w, s)
}

func CreateStore(w http.ResponseWriter, r *http.Request) {
	var s models.Store
	if !decodeJSON(w, r, &s) {
		return
	}
	s.Name = strings.TrimSpace(s.Name)
	s.AdminLogin = strings.TrimSpace(s.AdminLogin)
	s.Email = strings.TrimSpace(s.Email)

	if s.Name == "" || s.AdminLogin == "" || s.AdminPassword == "" {
		respondError(w, http.StatusBadRequest, "Nom, login et mot de passe requis")
		return
	}
	if len(s.AdminLogin) < 3 || len(s.AdminPassword) < 4 {
		respondError(w, http.StatusBadRequest, "Login (3+) et mot de passe (4+) trop courts")
		return
	}
	if len(s.Name) > 255 || len(s.AdminLogin) > 255 {
		respondError(w, http.StatusBadRequest, "Champs trop longs")
		return
	}

	if s.ID == "" {
		s.ID = uuid.New().String()
	}
	if s.DisplayID == "" {
		s.DisplayID = generateDisplayID()
	}
	now := time.Now()
	s.CreatedAt = now
	s.UpdatedAt = now

	var loginExists int
	database.DB.QueryRow("SELECT COUNT(*) FROM stores WHERE admin_login = ?", s.AdminLogin).Scan(&loginExists)
	if loginExists > 0 {
		respondError(w, http.StatusConflict, "Ce login administrateur est déjà utilisé")
		return
	}
	database.DB.QueryRow("SELECT COUNT(*) FROM secretaries WHERE login = ?", s.AdminLogin).Scan(&loginExists)
	if loginExists > 0 {
		respondError(w, http.StatusConflict, "Ce login est déjà utilisé par un secrétaire ou surveillant")
		return
	}

	s.AdminPassword = hashPassword(sha256Hex(s.AdminPassword))

	_, err := database.DB.Exec(
		"INSERT INTO stores (id, display_id, name, admin_login, admin_password, email, phone, backup_enabled, created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
		s.ID, s.DisplayID, s.Name, s.AdminLogin, s.AdminPassword, s.Email, s.Phone, s.BackupEnabled, s.CreatedAt, s.UpdatedAt,
	)
	if err != nil {
		log.Printf("[CREATE_STORE] Insert error: %v", err)
		respondError(w, http.StatusInternalServerError, err.Error())
		return
	}

	s.AdminPassword = ""
	respondSuccess(w, s)
}

func UpdateStore(w http.ResponseWriter, r *http.Request) {
	id := mux.Vars(r)["id"]

	var data map[string]interface{}
	if !decodeJSON(w, r, &data) {
		return
	}

	canonical := canonicalize("stores", data)
	if len(canonical) == 0 {
		respondError(w, http.StatusBadRequest, "Aucune donnée valide")
		return
	}
	canonical["updated_at"] = time.Now().Format("2006-01-02 15:04:05")
	delete(canonical, "id")

	query := "UPDATE stores SET "
	var args []interface{}
	first := true
	for key, value := range canonical {
		if !first {
			query += ", "
		}
		query += key + " = ?"
		args = append(args, value)
		first = false
	}
	query += " WHERE id = ?"
	args = append(args, id)

	_, err := database.DB.Exec(query, args...)
	if err != nil {
		respondError(w, http.StatusInternalServerError, err.Error())
		return
	}
	respondSuccess(w, nil)
}

func DeleteStore(w http.ResponseWriter, r *http.Request) {
	id := mux.Vars(r)["id"]
	if id == "" {
		respondError(w, http.StatusBadRequest, "Identifiant requis")
		return
	}

	tx, err := database.DB.Begin()
	if err != nil {
		respondError(w, http.StatusInternalServerError, err.Error())
		return
	}
	defer tx.Rollback()

	tables := []string{
		"order_items",
		"payment_records",
		"stock_movements",
		"reports",
		"subscriptions",
		"secretaries",
		"sessions",
		"settings",
		"products",
		"orders",
		"categories",
		"clients",
	}
	for _, table := range tables {
		if _, err := tx.Exec("DELETE FROM "+table+" WHERE store_id = ?", id); err != nil {
			respondError(w, http.StatusInternalServerError, "Suppression de "+table+" : "+err.Error())
			return
		}
	}

	res, err := tx.Exec("DELETE FROM stores WHERE id = ?", id)
	if err != nil {
		respondError(w, http.StatusInternalServerError, err.Error())
		return
	}
	if n, _ := res.RowsAffected(); n == 0 {
		respondError(w, http.StatusNotFound, "Boutique non trouvée")
		return
	}

	if err := tx.Commit(); err != nil {
		respondError(w, http.StatusInternalServerError, err.Error())
		return
	}
	respondSuccess(w, nil)
}

// ─── Auth ───────────────────────────────────────────────

func Login(w http.ResponseWriter, r *http.Request) {
	defer func() {
		if r := recover(); r != nil {
			log.Printf("[LOGIN] PANIC recovered: %v", r)
			respondError(w, http.StatusInternalServerError, "Erreur interne serveur")
		}
	}()

	var req models.LoginRequest
	if !decodeJSON(w, r, &req) {
		return
	}
	req.Login = strings.TrimSpace(req.Login)
	deviceID := strings.TrimSpace(req.DeviceID)
	log.Printf("[LOGIN] Tentative de connexion: login=%q, autoCreate=%v", req.Login, req.AutoCreate)

	// Administrateur de boutique
	var s models.Store
	var isVerified bool
	err := database.DB.QueryRow(
		"SELECT id, display_id, name, admin_login, admin_password, email, backup_enabled, is_verified FROM stores WHERE admin_login = ?",
		req.Login,
	).Scan(&s.ID, &s.DisplayID, &s.Name, &s.AdminLogin, &s.AdminPassword, &s.Email, &s.BackupEnabled, &isVerified)

	switch {
	case err == nil:
		if !isVerified {
			respondError(w, http.StatusForbidden, "Email non vérifié. Vérifiez votre boîte mail.")
			return
		}
if !checkPassword(req.Password, s.AdminPassword) && !checkPassword(sha256Hex(req.Password), s.AdminPassword) {
			// Password mismatch - if autoCreate requested, just update password and login
			if req.AutoCreate {
				log.Printf("[LOGIN] Password mismatch for login=%q, autoCreate=true -> updating password", req.Login)
				ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
				defer cancel()
				_, err := database.DB.ExecContext(ctx,
					`UPDATE stores SET admin_password=?, updated_at=? WHERE id=?`,
					hashPassword(sha256Hex(req.Password)), time.Now(), s.ID,
				)
				if err != nil {
					log.Printf("[LOGIN] Password update failed: %v", err)
					respondError(w, http.StatusInternalServerError, "Erreur mise à jour mot de passe")
					return
				}

				log.Printf("[LOGIN] Updated password for store: id=%s", s.ID)
				s.AdminPassword = ""
				token, terr := middleware.GenerateToken(s.ID, middleware.RoleStoreAdmin, s.AdminLogin)
				if terr != nil {
					respondError(w, http.StatusInternalServerError, "Erreur serveur")
					return
				}
				middleware.RegisterSession("admin", s.ID, s.ID, deviceID, token)
				respondSuccess(w, models.LoginResponse{Token: token, Store: s, Role: middleware.RoleStoreAdmin})
				return
			}
			respondError(w, http.StatusUnauthorized, "Login ou mot de passe incorrect")
			return
		}
		log.Printf("[LOGIN] Succès administrateur: id=%s", s.ID)
		s.AdminPassword = ""
		token, terr := middleware.GenerateToken(s.ID, middleware.RoleStoreAdmin, s.AdminLogin)
		if terr != nil {
			respondError(w, http.StatusInternalServerError, "Erreur serveur")
			return
		}
		middleware.RegisterSession("admin", s.ID, s.ID, deviceID, token)
		respondSuccess(w, models.LoginResponse{Token: token, Store: s, Role: middleware.RoleStoreAdmin})
		return
	case err != sql.ErrNoRows:
		respondError(w, http.StatusInternalServerError, err.Error())
		return
	}

	// Auto-create or merge store if requested and not found
	if req.AutoCreate {
		log.Printf("[LOGIN] Auto-create/merge store for login=%q (storeId=%q)", req.Login, req.StoreID)

		now := time.Now()

		// First, check if a store with this email or login already exists
		var existingStore models.Store
		err := database.DB.QueryRow(
			`SELECT id, display_id, name, admin_login, admin_password, email, backup_enabled, created_at, updated_at 
			FROM stores WHERE email = ? OR admin_login = ?`,
			req.Email, req.Login,
		).Scan(&existingStore.ID, &existingStore.DisplayID, &existingStore.Name, &existingStore.AdminLogin, &existingStore.AdminPassword, &existingStore.Email, &existingStore.BackupEnabled, &existingStore.CreatedAt, &existingStore.UpdatedAt)

		var storeID string
		var displayID string
		var storeName string
		var email string

		if err == nil {
			// Store exists - MERGE: update with local data, keep server ID
			log.Printf("[LOGIN] Merging with existing store: id=%s", existingStore.ID)
			storeID = existingStore.ID
			displayID = req.DisplayID
			if displayID == "" {
				displayID = existingStore.DisplayID
			}
			if displayID == "" {
				displayID = generateDisplayID()
			}
			storeName = req.StoreName
if storeName == "" {
			storeName = existingStore.Name
		}
		if storeName == "" {
			storeName = "Boutique"
		}
		email = req.Email
		if email == "" {
			email = existingStore.Email
		}

			// Update existing store with local data
			_, err = database.DB.Exec(
				`UPDATE stores SET display_id=?, name=?, admin_login=?, admin_password=?, email=?, backup_enabled=?, updated_at=?
				WHERE id=?`,
				displayID, storeName, req.Login, hashPassword(sha256Hex(req.Password)), req.Email, true, now, storeID,
			)
			if err != nil {
				log.Printf("[LOGIN] Merge failed: %v", err)
				respondError(w, http.StatusInternalServerError, "Erreur mise à jour compte")
				return
			}

			log.Printf("[LOGIN] Merged with existing store: id=%s", storeID)
			s = existingStore
			s.DisplayID = displayID
			s.Name = storeName
			s.AdminLogin = req.Login
			s.Email = email
			s.UpdatedAt = now
		} else {
			// No existing store - CREATE NEW with local data
			log.Printf("[LOGIN] Creating new store with local data")
			storeID = req.StoreID
			if storeID == "" {
				storeID = uuid.New().String()
			}
			displayID = req.DisplayID
			if displayID == "" {
				displayID = generateDisplayID()
			}
			storeName = req.StoreName
			if storeName == "" {
				storeName = "Boutique"
			}
email = req.Email
		if email == "" {
			email = req.Login + "@gestboutique.local"
		}

			now := time.Now()
			newStore := models.Store{
				ID:             storeID,
				DisplayID:      displayID,
				Name:           storeName,
				AdminLogin:     req.Login,
				AdminPassword:  hashPassword(sha256Hex(req.Password)),
				Email:          email,
				BackupEnabled:  true,
				TotalOrders:    0,
				TotalRevenue:   0,
				CreatedAt:      now,
				UpdatedAt:      now,
			}

			_, err := database.DB.Exec(
				`INSERT INTO stores (id, display_id, name, admin_login, admin_password, email, backup_enabled, created_at, updated_at) 
				VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`,
				newStore.ID, newStore.DisplayID, newStore.Name, newStore.AdminLogin,
				newStore.AdminPassword, newStore.Email, newStore.BackupEnabled, now, now,
			)
			if err != nil {
				log.Printf("[LOGIN] Auto-create failed: %v", err)
				respondError(w, http.StatusInternalServerError, "Erreur création compte")
				return
			}

			log.Printf("[LOGIN] Auto-created store: id=%s", newStore.ID)
			s = newStore
		}

		s.AdminPassword = ""
		token, terr := middleware.GenerateToken(s.ID, middleware.RoleStoreAdmin, s.AdminLogin)
		if terr != nil {
			respondError(w, http.StatusInternalServerError, "Erreur serveur")
			return
		}
		middleware.RegisterSession("admin", s.ID, s.ID, deviceID, token)
		respondSuccess(w, models.LoginResponse{Token: token, Store: s, Role: middleware.RoleStoreAdmin})
		return
	}

	// Secrétaire...
	var store models.Store
	var secPassword, secRole, secID, secLogin string
	secErr := database.DB.QueryRow(
		"SELECT s.id, s.display_id, s.name, s.admin_login, s.email, s.backup_enabled, sec.password, sec.role, sec.id, sec.login FROM stores s JOIN secretaries sec ON s.id = sec.store_id WHERE sec.login = ?",
		req.Login,
	).Scan(&store.ID, &store.DisplayID, &store.Name, &store.AdminLogin, &store.Email, &store.BackupEnabled, &secPassword, &secRole, &secID, &secLogin)

	switch {
	case secErr == nil:
		if !checkPassword(req.Password, secPassword) && !checkPassword(sha256Hex(req.Password), secPassword) {
			respondError(w, http.StatusUnauthorized, "Login ou mot de passe incorrect")
			return
		}
		if secRole != "surveillant" {
			secRole = "secretaire"
		}
		log.Printf("[LOGIN] Succès secrétaire: id=%s", secID)
		store.AdminPassword = ""
		token, terr := middleware.GenerateToken(store.ID, secRole, secLogin)
		if terr != nil {
			respondError(w, http.StatusInternalServerError, "Erreur serveur")
			return
		}
		middleware.RegisterSession("secretary", secID, store.ID, deviceID, token)
		respondSuccess(w, models.LoginResponse{Token: token, Store: store, Role: secRole})
		return
	case secErr != sql.ErrNoRows:
		respondError(w, http.StatusInternalServerError, secErr.Error())
		return
	}

	log.Printf("[LOGIN] Échec: aucun compte trouvé")
	respondError(w, http.StatusNotFound, "Compte non trouvé")
}

// ─── Statistiques admin ──────────────────────────────────

func GetAdminOverview(w http.ResponseWriter, r *http.Request) {
	// Récupérer le compte total
	var totalStores int
	database.DB.QueryRow("SELECT COUNT(*) FROM stores").Scan(&totalStores)

	var totalOrders int
	database.DB.QueryRow("SELECT COUNT(*) FROM orders WHERE status = 'completed'").Scan(&totalOrders)

	var totalRevenue int64
	database.DB.QueryRow("SELECT COALESCE(SUM(total),0) FROM orders WHERE status = 'completed'").Scan(&totalRevenue)

	var totalClients int
	database.DB.QueryRow("SELECT COUNT(*) FROM clients").Scan(&totalClients)

	respondSuccess(w, map[string]interface{}{
		"totalStores":    totalStores,
		"totalOrders":    totalOrders,
		"totalRevenue":   totalRevenue,
		"totalRevenueFmt": formatCurrencyGo(totalRevenue),
		"totalClients":   totalClients,
	})
}

func formatCurrencyGo(amount int64) string {
	if amount == 0 {
		return "0 FCFA"
	}
	if amount >= 1000000 {
		return fmt.Sprintf("%.1fM FCFA", float64(amount)/1000000)
	} else if amount >= 1000 {
		return fmt.Sprintf("%.0k FCFA", float64(amount)/1000)
	}
	return fmt.Sprintf("%d FCFA", amount)
}

// ─── Base de données (taille MySQL) ─────────────────────

func GetDatabaseSize(w http.ResponseWriter, r *http.Request) {
	rows, err := database.DB.Query(`
		SELECT table_name, table_rows, data_length, index_length
		FROM information_schema.tables
		WHERE table_schema = DATABASE()
		ORDER BY (data_length + index_length) DESC`)
	if err != nil {
		respondError(w, http.StatusInternalServerError, err.Error())
		return
	}
	defer rows.Close()

	tables := make([]map[string]interface{}, 0)
	var totalSize int64
	var totalRows int64

	for rows.Next() {
		var name string
		var tRows, dataLen, idxLen int64
		if err := rows.Scan(&name, &tRows, &dataLen, &idxLen); err != nil {
			continue
		}
		size := dataLen + idxLen
		totalSize += size
		totalRows += tRows
		tables = append(tables, map[string]interface{}{
			"name":        name,
			"rows":        tRows,
			"dataLength":  dataLen,
			"indexLength": idxLen,
			"size":        size,
		})
	}

	var dbSize int64
	var dataFree int64
	database.DB.QueryRow(`
		SELECT COALESCE(SUM(data_length+index_length),0), COALESCE(SUM(data_free),0)
		FROM information_schema.tables WHERE table_schema = DATABASE()`).Scan(&dbSize, &dataFree)

	var dbName string
	database.DB.QueryRow(`SELECT DATABASE()`).Scan(&dbName)

	respondSuccess(w, map[string]interface{}{
		"database":   dbName,
		"totalSize":  dbSize,
		"dataFree":   dataFree,
		"totalRows":  totalRows,
		"tableCount": len(tables),
		"tables":     tables,
	})
}

// ─── Taille de stockage par boutique ────────────────────

var storeScopedTables = []string{
	"categories",
	"clients",
	"products",
	"stock_movements",
	"orders",
	"order_items",
	"payment_records",
	"reports",
	"secretaries",
	"settings",
	"subscriptions",
}

func GetStoreStorageSizes(w http.ResponseWriter, r *http.Request) {
	avgRowSizes := make(map[string]float64)
	trows, err := database.DB.Query(`
		SELECT table_name,
		       COALESCE((data_length + index_length) / GREATEST(table_rows, 1), 0)
		FROM information_schema.tables
		WHERE table_schema = DATABASE()`)
	if err != nil {
		respondError(w, http.StatusInternalServerError, err.Error())
		return
	}
	for trows.Next() {
		var name string
		var avg float64
		if err := trows.Scan(&name, &avg); err == nil {
			avgRowSizes[name] = avg
		}
	}
	trows.Close()

	counts := make(map[string]map[string]float64)
	for _, table := range storeScopedTables {
		if _, exists := avgRowSizes[table]; !exists {
			continue
		}
		crows, err := database.DB.Query("SELECT store_id, COUNT(*) FROM " + table + " GROUP BY store_id")
		if err != nil {
			continue
		}
		for crows.Next() {
			var storeID string
			var cnt float64
			if err := crows.Scan(&storeID, &cnt); err == nil {
				if counts[storeID] == nil {
					counts[storeID] = make(map[string]float64)
				}
				counts[storeID][table] = cnt
			}
		}
		crows.Close()
	}

	storeAvg := avgRowSizes["stores"]

	var totalSize int64
	sizes := []map[string]interface{}{}
	srows, err := database.DB.Query("SELECT id, name FROM stores ORDER BY created_at DESC")
	if err != nil {
		respondError(w, http.StatusInternalServerError, err.Error())
		return
	}
	defer srows.Close()
	for srows.Next() {
		var id, name string
		if err := srows.Scan(&id, &name); err != nil {
			continue
		}
		var size float64 = storeAvg
		perTable := map[string]float64{}
		for table, avg := range avgRowSizes {
			cnt, ok := counts[id][table]
			if !ok || cnt <= 0 {
				continue
			}
			s := cnt * avg
			perTable[table] = s
			size += s
		}
		sizes = append(sizes, map[string]interface{}{
			"storeId":     id,
			"storeName":   name,
			"storageSize": int64(size),
			"tables":      perTable,
		})
		totalSize += int64(size)
	}

	respondSuccess(w, map[string]interface{}{
		"totalSize": totalSize,
		"sizes":     sizes,
	})
}

// ─── Récupération de mot de passe ───────────────────────

func RecoverAccount(w http.ResponseWriter, r *http.Request) {
	var req struct {
		Email string `json:"email"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		respondError(w, http.StatusBadRequest, "Données invalides")
		return
	}

	email := strings.ToLower(strings.TrimSpace(req.Email))
	if email == "" {
		respondError(w, http.StatusBadRequest, "Email requis")
		return
	}

	var storeID, login, storeName, role string

	err := database.DB.QueryRow(
		"SELECT id, admin_login, name FROM stores WHERE LOWER(email) = ?", email,
	).Scan(&storeID, &login, &storeName)
	switch {
	case err == nil:
		role = "admin"
	case err == sql.ErrNoRows:
		err = database.DB.QueryRow(
			"SELECT s.id, sec.login, s.name FROM secretaries sec JOIN stores s ON s.id = sec.store_id WHERE LOWER(sec.email) = ?", email,
		).Scan(&storeID, &login, &storeName)
		if err == nil {
			role = "secretaire"
		}
	default:
		role = ""
	}

	if role == "" {
		respondSuccess(w, map[string]interface{}{"found": false})
		return
	}

	tempPassword := generateTempPassword(8)
	newHash := hashPassword(sha256Hex(tempPassword))

	var execErr error
	if role == "admin" {
		_, execErr = database.DB.Exec("UPDATE stores SET admin_password = ? WHERE id = ?", newHash, storeID)
	} else {
		_, execErr = database.DB.Exec("UPDATE secretaries SET password = ? WHERE store_id = ? AND login = ?", newHash, storeID, login)
	}
	if execErr != nil {
		respondError(w, http.StatusInternalServerError, execErr.Error())
		return
	}

	respondSuccess(w, map[string]interface{}{
		"found":             true,
		"role":              role,
		"login":             login,
		"storeName":         storeName,
		"temporaryPassword": tempPassword,
	})
}

func sha256Hex(s string) string {
	h := sha256.New()
	h.Write([]byte(s))
	return hex.EncodeToString(h.Sum(nil))
}

func generateTempPassword(length int) string {
	const chars = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz23456789"
	b := make([]byte, length)
	if _, err := rand.Read(b); err != nil {
		now := time.Now().UnixNano()
		for i := range b {
			b[i] = chars[now%int64(len(chars))]
			now /= int64(len(chars))
		}
		return string(b)
	}
	for i := range b {
		b[i] = chars[int(b[i])%len(chars)]
	}
	return string(b)
}

// ─── CRUD générique ─────────────────────────────────────

func GetItems(w http.ResponseWriter, r *http.Request, table string, storeID string) {
	page, _ := strconv.Atoi(r.URL.Query().Get("page"))
	perPage, _ := strconv.Atoi(r.URL.Query().Get("perPage"))
	if page < 1 {
		page = 1
	}
	if perPage < 1 || perPage > 50000 {
		perPage = 10000
	}
	offset := (page - 1) * perPage

	var total int
	database.DB.QueryRow("SELECT COUNT(*) FROM "+table+" WHERE store_id = ?", storeID).Scan(&total)

	rows, err := database.DB.Query("SELECT * FROM "+table+" WHERE store_id = ? ORDER BY created_at DESC LIMIT ? OFFSET ?", storeID, perPage, offset)
	if err != nil {
		respondError(w, http.StatusInternalServerError, err.Error())
		return
	}
	defer rows.Close()

	allowed := tableColumns[table]
	columns, _ := rows.Columns()
	colTypes, _ := rows.ColumnTypes()
	numericCols := make(map[string]bool)
	for i, ct := range colTypes {
		dbType := strings.ToUpper(ct.DatabaseTypeName())
		switch dbType {
		case "TINYINT", "SMALLINT", "MEDIUMINT", "INT", "INTEGER", "BIGINT",
			"DECIMAL", "FLOAT", "DOUBLE", "REAL", "NUMERIC", "FIXED":
			numericCols[columns[i]] = true
		}
	}
	items := []map[string]interface{}{}
	for rows.Next() {
		values := make([]interface{}, len(columns))
		valuePtrs := make([]interface{}, len(columns))
		for i := range values {
			valuePtrs[i] = &values[i]
		}
		rows.Scan(valuePtrs...)
		item := make(map[string]interface{})
		for i, col := range columns {
			if allowed != nil && !allowed[col] {
				continue
			}
			val := values[i]
			camel := columnToCamel[col]
			if camel == "" {
				camel = col
			}
			if camel == "isActive" || strings.HasPrefix(camel, "can") {
				switch v := val.(type) {
				case []byte:
					item[camel] = string(v) == "1" || string(v) == "true"
				case int64:
					item[camel] = v != 0
				case float64:
					item[camel] = v != 0
				default:
					item[camel] = val
				}
				continue
			}
			if t, ok := val.(time.Time); ok {
				item[camel] = t.UnixMilli()
			} else if b, ok := val.([]byte); ok {
				s := string(b)
				if numericCols[col] || col == "id" || strings.HasSuffix(col, "_id") {
					if f, err := strconv.ParseFloat(s, 64); err == nil {
						item[camel] = f
					} else {
						item[camel] = s
					}
				} else {
					item[camel] = s
				}
			} else {
				item[camel] = val
			}
		}
		items = append(items, item)
	}

	respondSuccess(w, models.ListResponse{
		Items:      items,
		TotalItems: total,
		Page:       page,
		PerPage:    perPage,
	})
}

func CreateItem(w http.ResponseWriter, r *http.Request, table string) {
	var data map[string]interface{}
	if !decodeJSON(w, r, &data) {
		return
	}

	canonical := canonicalize(table, data)
	if len(canonical) == 0 {
		respondError(w, http.StatusBadRequest, "Aucune donnée valide")
		return
	}
	// Si le client fournit un id (entier local), on le conserve pour que la
	// correspondance locale <-> serveur reste stable. Sinon on génère un UUID.
	if table == "reports" {
		rk := strings.TrimSpace(fmt.Sprintf("%v", canonical["report_key"]))
		if rk == "" || rk == "<nil>" {
			for _, k := range []string{"reportKey", "report_key", "key"} {
				if v, ok := data[k]; ok && v != nil {
					s := strings.TrimSpace(fmt.Sprintf("%v", v))
					if s != "" && s != "<nil>" {
						rk = s
						break
					}
				}
			}
		}
		validKey := strings.HasPrefix(rk, "daily_") ||
			strings.HasPrefix(rk, "weekly_") ||
			strings.HasPrefix(rk, "monthly_") ||
			strings.HasPrefix(rk, "yearly_")
		if !validKey {
			// Ignorer silencieusement les anciens enregistrements de rapport sans
			// clé valide afin de ne pas bloquer la synchronisation client.
			respondSuccess(w, data)
			return
		}
		canonical["report_key"] = rk
		canonical["id"] = rk
		if d, ok := canonical["data"]; !ok || d == nil || fmt.Sprintf("%v", d) == "" {
			if raw, err := json.Marshal(data); err == nil {
				canonical["data"] = string(raw)
			}
		}
	} else if id, ok := canonical["id"]; !ok || id == nil || fmt.Sprintf("%v", id) == "" {
		canonical["id"] = uuid.New().String()
	} else {
		canonical["id"] = fmt.Sprintf("%v", id)
	}
	now := time.Now().Format("2006-01-02 15:04:05")
	canonical["updated_at"] = now
	if _, ok := canonical["created_at"]; !ok {
		canonical["created_at"] = now
	}

	if pwd, ok := canonical["password"].(string); ok && pwd != "" {
		canonical["password"] = hashPassword(sha256Hex(pwd))
	}

	// Colonnes dans un ordre déterministe : created_at et id en premier
	var cols []string
	if _, ok := canonical["created_at"]; ok {
		cols = append(cols, "created_at")
	}
	cols = append(cols, "id")
	cols = append(cols, "updated_at")
	for key := range canonical {
		if key == "created_at" || key == "id" || key == "updated_at" {
			continue
		}
		cols = append(cols, key)
	}

	query := "INSERT INTO " + table + " (" + strings.Join(cols, ", ") + ") VALUES ("
	var args []interface{}
	for i, col := range cols {
		if i > 0 {
			query += ", "
		}
		query += "?"
		args = append(args, canonical[col])
	}
	query += ")"
	query += " ON DUPLICATE KEY UPDATE "
	updates := make([]string, 0, len(cols)-1)
	for _, col := range cols {
		if col == "id" || col == "created_at" {
			continue
		}
		updates = append(updates, col+" = VALUES("+col+")")
	}
	query += strings.Join(updates, ", ")

	_, err := database.DB.Exec(query, args...)
	if err != nil {
		respondError(w, http.StatusInternalServerError, err.Error())
		return
	}
	delete(canonical, "password")
	respondSuccess(w, canonical)
}

func scopedStoreID(r *http.Request) (string, bool) {
	storeID := r.URL.Query().Get("storeId")
	if storeID == "" {
		return "", false
	}
	return storeID, true
}

func UpdateItem(w http.ResponseWriter, r *http.Request, table string, id string) {
	storeID, ok := scopedStoreID(r)
	if !ok {
		respondError(w, http.StatusBadRequest, "Identifiant de boutique requis")
		return
	}

	var data map[string]interface{}
	if !decodeJSON(w, r, &data) {
		return
	}

	canonical := canonicalize(table, data)
	if len(canonical) == 0 {
		respondError(w, http.StatusBadRequest, "Aucune donnée valide")
		return
	}
	canonical["updated_at"] = time.Now().Format("2006-01-02 15:04:05")
	// La donnée doit rester liée à son compte d'origine.
	delete(canonical, "id")
	delete(canonical, "store_id")

	if pwd, ok := canonical["password"].(string); ok && pwd != "" {
		canonical["password"] = hashPassword(sha256Hex(pwd))
	}

	query := "UPDATE " + table + " SET "
	var args []interface{}
	first := true
	for key, value := range canonical {
		if !first {
			query += ", "
		}
		query += key + " = ?"
		args = append(args, value)
		first = false
	}
	query += " WHERE id = ? AND store_id = ?"
	args = append(args, id, storeID)

	res, err := database.DB.Exec(query, args...)
	if err != nil {
		respondError(w, http.StatusInternalServerError, err.Error())
		return
	}
	if n, _ := res.RowsAffected(); n == 0 {
		respondError(w, http.StatusNotFound, "Élément non trouvé")
		return
	}
	respondSuccess(w, nil)
}

func DeleteItem(w http.ResponseWriter, r *http.Request, table string, id string) {
	storeID, ok := scopedStoreID(r)
	if !ok {
		respondError(w, http.StatusBadRequest, "Identifiant de boutique requis")
		return
	}

	query := "DELETE FROM " + table + " WHERE id = ? AND store_id = ?"
	args := []interface{}{id, storeID}
	res, err := database.DB.Exec(query, args...)
	if err != nil {
		respondError(w, http.StatusInternalServerError, err.Error())
		return
	}
	if n, _ := res.RowsAffected(); n == 0 {
		respondError(w, http.StatusNotFound, "Élément non trouvé")
		return
	}
	respondSuccess(w, nil)
}

// ─── Handlers par collection ────────────────────────────

func GetCategories(w http.ResponseWriter, r *http.Request) {
	GetItems(w, r, "categories", mux.Vars(r)["storeId"])
}

func CreateCategory(w http.ResponseWriter, r *http.Request) {
	CreateItem(w, r, "categories")
}

func UpdateCategory(w http.ResponseWriter, r *http.Request) {
	UpdateItem(w, r, "categories", mux.Vars(r)["id"])
}

func DeleteCategory(w http.ResponseWriter, r *http.Request) {
	DeleteItem(w, r, "categories", mux.Vars(r)["id"])
}

func GetClients(w http.ResponseWriter, r *http.Request) {
	GetItems(w, r, "clients", mux.Vars(r)["storeId"])
}

func CreateClient(w http.ResponseWriter, r *http.Request) {
	CreateItem(w, r, "clients")
}

func UpdateClient(w http.ResponseWriter, r *http.Request) {
	UpdateItem(w, r, "clients", mux.Vars(r)["id"])
}

func DeleteClient(w http.ResponseWriter, r *http.Request) {
	DeleteItem(w, r, "clients", mux.Vars(r)["id"])
}

func GetProducts(w http.ResponseWriter, r *http.Request) {
	GetItems(w, r, "products", mux.Vars(r)["storeId"])
}

func CreateProduct(w http.ResponseWriter, r *http.Request) {
	CreateItem(w, r, "products")
}

func UpdateProduct(w http.ResponseWriter, r *http.Request) {
	UpdateItem(w, r, "products", mux.Vars(r)["id"])
}

func DeleteProduct(w http.ResponseWriter, r *http.Request) {
	DeleteItem(w, r, "products", mux.Vars(r)["id"])
}

func GetStockMovements(w http.ResponseWriter, r *http.Request) {
	GetItems(w, r, "stock_movements", mux.Vars(r)["storeId"])
}

func CreateStockMovement(w http.ResponseWriter, r *http.Request) {
	CreateItem(w, r, "stock_movements")
}

func GetOrderItems(w http.ResponseWriter, r *http.Request) {
	GetItems(w, r, "order_items", mux.Vars(r)["storeId"])
}

func CreateOrderItem(w http.ResponseWriter, r *http.Request) {
	CreateItem(w, r, "order_items")
}

func UpdateOrderItem(w http.ResponseWriter, r *http.Request) {
	UpdateItem(w, r, "order_items", mux.Vars(r)["id"])
}

func DeleteOrderItem(w http.ResponseWriter, r *http.Request) {
	DeleteItem(w, r, "order_items", mux.Vars(r)["id"])
}

func GetOrders(w http.ResponseWriter, r *http.Request) {
	GetItems(w, r, "orders", mux.Vars(r)["storeId"])
}

func CreateOrder(w http.ResponseWriter, r *http.Request) {
	CreateItem(w, r, "orders")
}

func UpdateOrder(w http.ResponseWriter, r *http.Request) {
	UpdateItem(w, r, "orders", mux.Vars(r)["id"])
}

func DeleteOrder(w http.ResponseWriter, r *http.Request) {
	DeleteItem(w, r, "orders", mux.Vars(r)["id"])
}

func UpdateOrderStatus(w http.ResponseWriter, r *http.Request) {
	id := mux.Vars(r)["id"]
	storeID, ok := scopedStoreID(r)
	if !ok {
		respondError(w, http.StatusBadRequest, "Identifiant de boutique requis")
		return
	}
	var data struct {
		Status int `json:"status"`
	}
	if err := json.NewDecoder(r.Body).Decode(&data); err != nil {
		respondError(w, http.StatusBadRequest, "Données invalides")
		return
	}

	query := "UPDATE orders SET status = ?, updated_at = NOW() WHERE id = ? AND store_id = ?"
	args := []interface{}{data.Status, id, storeID}

	res, err := database.DB.Exec(query, args...)
	if err != nil {
		respondError(w, http.StatusInternalServerError, err.Error())
		return
	}
	if n, _ := res.RowsAffected(); n == 0 {
		respondError(w, http.StatusNotFound, "Commande non trouvée")
		return
	}
	respondSuccess(w, nil)
}

func GetSettings(w http.ResponseWriter, r *http.Request) {
	storeID := mux.Vars(r)["storeId"]
	var s models.Settings
	err := database.DB.QueryRow("SELECT id, store_id, company_name, is_dark_mode, logo_base64, smtp_email, smtp_password, smtp_host, smtp_port, invoice_type, ticket_width, ticket_comment, auto_print, printer_mac_address, printer_name FROM settings WHERE store_id = ?", storeID).
		Scan(&s.ID, &s.StoreID, &s.CompanyName, &s.IsDarkMode, &s.LogoBase64, &s.SmtpEmail, &s.SmtpPassword, &s.SmtpHost, &s.SmtpPort, &s.InvoiceType, &s.TicketWidth, &s.TicketComment, &s.AutoPrint, &s.PrinterMacAddress, &s.PrinterName)
	if err == sql.ErrNoRows {
		respondSuccess(w, nil)
		return
	}
	if err != nil {
		respondError(w, http.StatusInternalServerError, err.Error())
		return
	}
	s.SmtpPassword = ""
	respondSuccess(w, s)
}

func UpsertSettings(w http.ResponseWriter, r *http.Request) {
	var s models.Settings
	if err := json.NewDecoder(r.Body).Decode(&s); err != nil {
		respondError(w, http.StatusBadRequest, "Données invalides")
		return
	}

	var existing string
	database.DB.QueryRow("SELECT id FROM settings WHERE store_id = ?", s.StoreID).Scan(&existing)

	if existing == "" {
		s.ID = uuid.New().String()
		_, err := database.DB.Exec(
			"INSERT INTO settings (id, store_id, company_name, is_dark_mode, logo_base64, smtp_email, smtp_password, smtp_host, smtp_port, invoice_type, ticket_width, ticket_comment, auto_print, printer_mac_address, printer_name) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
			s.ID, s.StoreID, s.CompanyName, s.IsDarkMode, s.LogoBase64, s.SmtpEmail, s.SmtpPassword, s.SmtpHost, s.SmtpPort, s.InvoiceType, s.TicketWidth, s.TicketComment, s.AutoPrint, s.PrinterMacAddress, s.PrinterName,
		)
		if err != nil {
			respondError(w, http.StatusInternalServerError, err.Error())
			return
		}
	} else {
		if s.SmtpPassword == "" {
			database.DB.QueryRow("SELECT smtp_password FROM settings WHERE store_id = ?", s.StoreID).Scan(&s.SmtpPassword)
		}
		_, err := database.DB.Exec(
			"UPDATE settings SET company_name = ?, is_dark_mode = ?, logo_base64 = ?, smtp_email = ?, smtp_password = ?, smtp_host = ?, smtp_port = ?, invoice_type = ?, ticket_width = ?, ticket_comment = ?, auto_print = ?, printer_mac_address = ?, printer_name = ? WHERE store_id = ?",
			s.CompanyName, s.IsDarkMode, s.LogoBase64, s.SmtpEmail, s.SmtpPassword, s.SmtpHost, s.SmtpPort, s.InvoiceType, s.TicketWidth, s.TicketComment, s.AutoPrint, s.PrinterMacAddress, s.PrinterName, s.StoreID,
		)
		if err != nil {
			respondError(w, http.StatusInternalServerError, err.Error())
			return
		}
	}
	respondSuccess(w, s)
}

func GetSubscription(w http.ResponseWriter, r *http.Request) {
	storeID := mux.Vars(r)["storeId"]
	s, err := loadSubscription(storeID)
	if err == sql.ErrNoRows {
		// Pas encore d'abonnement : l'essai gratuit est décidé ici (serveur).
		s, err = ensureTrial(storeID)
		if err == sql.ErrNoRows {
			respondSuccess(w, nil) // boutique inconnue
			return
		}
	}
	if err != nil {
		respondError(w, http.StatusInternalServerError, "Erreur serveur")
		return
	}
	respondSuccess(w, subscriptionResponse(s))
}

// UpsertSubscription : réservé à l'administration (Gest-Admin). Les
// applications passent par le paiement vérifié ou le code d'activation.
func UpsertSubscription(w http.ResponseWriter, r *http.Request) {
	if c := middleware.ClaimsFrom(r); c == nil || c.Role != middleware.RoleAppAdmin {
		respondError(w, http.StatusForbidden, "Seule l'administration peut modifier un abonnement")
		return
	}
	var s models.Subscription
	if err := json.NewDecoder(r.Body).Decode(&s); err != nil {
		respondError(w, http.StatusBadRequest, "Données invalides")
		return
	}

	var existing string
	database.DB.QueryRow("SELECT id FROM subscriptions WHERE store_id = ? ORDER BY is_active DESC, expiry_date DESC LIMIT 1", s.StoreID).
		Scan(&existing)

	if existing == "" {
		s.ID = uuid.New().String()
		_, err := database.DB.Exec(
			"INSERT INTO subscriptions (id, store_id, is_active, plan_type, is_annual, start_date, expiry_date, last_payment_date, extra_secretaries_count, auto_renew, is_trial) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
			s.ID, s.StoreID, s.IsActive, s.PlanType, s.IsAnnual, s.StartDate, s.ExpiryDate, s.LastPaymentDate, s.ExtraSecretariesCount, s.AutoRenew, s.IsTrial,
		)
		if err != nil {
			respondError(w, http.StatusInternalServerError, err.Error())
			return
		}
	} else {
		_, err := database.DB.Exec(
			"UPDATE subscriptions SET is_active = ?, plan_type = ?, is_annual = ?, start_date = ?, expiry_date = ?, last_payment_date = ?, extra_secretaries_count = ?, auto_renew = ?, is_trial = ? WHERE store_id = ?",
			s.IsActive, s.PlanType, s.IsAnnual, s.StartDate, s.ExpiryDate, s.LastPaymentDate, s.ExtraSecretariesCount, s.AutoRenew, s.IsTrial, s.StoreID,
		)
		if err != nil {
			respondError(w, http.StatusInternalServerError, err.Error())
			return
		}
	}
	if cur, err := loadSubscription(s.StoreID); err == nil {
		respondSuccess(w, subscriptionResponse(cur))
		return
	}
	respondSuccess(w, s)
}

func GetSecretaries(w http.ResponseWriter, r *http.Request) {
	GetItems(w, r, "secretaries", mux.Vars(r)["storeId"])
}

func CreateSecretary(w http.ResponseWriter, r *http.Request) {
	var data map[string]interface{}
	if !decodeJSON(w, r, &data) {
		return
	}

	canonical := canonicalize("secretaries", data)
	if len(canonical) == 0 {
		respondError(w, http.StatusBadRequest, "Aucune donnée valide")
		return
	}

	name := strings.TrimSpace(stringVal(canonical, "name"))
	login := strings.TrimSpace(stringVal(canonical, "login"))
	pwd := stringVal(canonical, "password")
	if name == "" || login == "" || pwd == "" {
		respondError(w, http.StatusBadRequest, "Nom, login et mot de passe requis")
		return
	}

	role := strings.TrimSpace(stringVal(canonical, "role"))
	if role != "surveillant" {
		role = "secretaire"
	}
	canonical["role"] = role

	// Unicité globale des logins : un même login ne peut être utilisé ni par
	// un administrateur, ni par un autre secrétaire/surveillant.
	var loginExists int
	database.DB.QueryRow("SELECT COUNT(*) FROM stores WHERE admin_login = ?", login).Scan(&loginExists)
	if loginExists > 0 {
		respondError(w, http.StatusConflict, "Ce login est déjà utilisé par un administrateur")
		return
	}
	database.DB.QueryRow("SELECT COUNT(*) FROM secretaries WHERE login = ?", login).Scan(&loginExists)
	if loginExists > 0 {
		respondError(w, http.StatusConflict, "Ce login est déjà utilisé par un secrétaire ou surveillant")
		return
	}

	storeID := strings.TrimSpace(stringVal(canonical, "store_id"))
	if storeID != "" {
		var planType int
		var extraCount int
		err := database.DB.QueryRow("SELECT plan_type, extra_secretaries_count FROM subscriptions WHERE store_id = ?", storeID).Scan(&planType, &extraCount)
		if err != nil {
			respondError(w, http.StatusForbidden, "Aucun abonnement actif pour cette boutique")
			return
		}

		var maxByRole int
		switch planType {
		case 2:
			maxByRole = 1
		case 3:
			maxByRole = 4 + extraCount
		}

		if maxByRole == 0 {
			respondError(w, http.StatusForbidden, "Votre abonnement ne permet pas de créer des secrétaires")
			return
		}

		var current int
		database.DB.QueryRow("SELECT COUNT(*) FROM secretaries WHERE store_id = ? AND role = ?", storeID, role).Scan(&current)
		if current >= maxByRole {
			respondError(w, http.StatusForbidden, "Limite atteinte pour ce rôle dans votre abonnement")
			return
		}
	}

	canonical["id"] = uuid.New().String()
	now := time.Now().Format("2006-01-02 15:04:05")
	canonical["created_at"] = now
	canonical["updated_at"] = now
	canonical["password"] = hashPassword(sha256Hex(pwd))

	query := "INSERT INTO secretaries ("
	values := "VALUES ("
	var args []interface{}
	first := true
	for key, value := range canonical {
		if !first {
			query += ", "
			values += ", "
		}
		query += key
		values += "?"
		args = append(args, value)
		first = false
	}
	query += ") " + values + ")"

	_, err := database.DB.Exec(query, args...)
	if err != nil {
		respondError(w, http.StatusInternalServerError, err.Error())
		return
	}
	delete(canonical, "password")
	respondSuccess(w, canonical)
}

func stringVal(data map[string]interface{}, key string) string {
	if v, ok := data[key].(string); ok {
		return v
	}
	return ""
}

func UpdateSecretary(w http.ResponseWriter, r *http.Request) {
	id := mux.Vars(r)["id"]
	storeID, ok := scopedStoreID(r)
	if !ok {
		respondError(w, http.StatusBadRequest, "Identifiant de boutique requis")
		return
	}

	var data map[string]interface{}
	if !decodeJSON(w, r, &data) {
		return
	}

	canonical := canonicalize("secretaries", data)
	if len(canonical) == 0 {
		respondError(w, http.StatusBadRequest, "Aucune donnée valide")
		return
	}
	if r, ok := canonical["role"].(string); ok {
		if strings.TrimSpace(r) != "surveillant" {
			canonical["role"] = "secretaire"
		}
	}
	delete(canonical, "id")
	delete(canonical, "store_id")
	canonical["updated_at"] = time.Now().Format("2006-01-02 15:04:05")

	// Unicité globale des logins (hors soi-même) : admin + secrétaires.
	if newLogin := strings.TrimSpace(stringVal(canonical, "login")); newLogin != "" {
		var loginExists int
		database.DB.QueryRow("SELECT COUNT(*) FROM stores WHERE admin_login = ?", newLogin).Scan(&loginExists)
		if loginExists > 0 {
			respondError(w, http.StatusConflict, "Ce login est déjà utilisé par un administrateur")
			return
		}
		database.DB.QueryRow("SELECT COUNT(*) FROM secretaries WHERE login = ? AND id <> ?", newLogin, id).Scan(&loginExists)
		if loginExists > 0 {
			respondError(w, http.StatusConflict, "Ce login est déjà utilisé par un secrétaire ou surveillant")
			return
		}
	}

	if pwd, ok := canonical["password"].(string); ok && pwd != "" {
		canonical["password"] = hashPassword(sha256Hex(pwd))
	} else {
		delete(canonical, "password")
	}

	query := "UPDATE secretaries SET "
	var args []interface{}
	first := true
	for key, value := range canonical {
		if !first {
			query += ", "
		}
		query += key + " = ?"
		args = append(args, value)
		first = false
	}
	query += " WHERE id = ? AND store_id = ?"
	args = append(args, id, storeID)

	res, err := database.DB.Exec(query, args...)
	if err != nil {
		respondError(w, http.StatusInternalServerError, err.Error())
		return
	}
	if n, _ := res.RowsAffected(); n == 0 {
		respondError(w, http.StatusNotFound, "Secrétaire non trouvé")
		return
	}
	respondSuccess(w, nil)
}

func DeleteSecretary(w http.ResponseWriter, r *http.Request) {
	DeleteItem(w, r, "secretaries", mux.Vars(r)["id"])
}

// Logout révoque la session de l'appareil courant (déconnexion volontaire),
// libérant ainsi sa place dans la limite d'appareils du compte.
func Logout(w http.ResponseWriter, r *http.Request) {
	header := r.Header.Get("Authorization")
	parts := strings.SplitN(header, " ", 2)
	if len(parts) == 2 && strings.EqualFold(parts[0], "Bearer") && parts[1] != "" {
		middleware.DeleteSessionByToken(parts[1])
	}
	respondSuccess(w, nil)
}

func GetReports(w http.ResponseWriter, r *http.Request) {
	GetItems(w, r, "reports", mux.Vars(r)["storeId"])
}

func CreateReport(w http.ResponseWriter, r *http.Request) {
	CreateItem(w, r, "reports")
}

func GetPaymentRecords(w http.ResponseWriter, r *http.Request) {
	GetItems(w, r, "payment_records", mux.Vars(r)["storeId"])
}

func CreatePaymentRecord(w http.ResponseWriter, r *http.Request) {
	CreateItem(w, r, "payment_records")
}

func UpdatePaymentRecord(w http.ResponseWriter, r *http.Request) {
	UpdateItem(w, r, "payment_records", mux.Vars(r)["id"])
}

func DeletePaymentRecord(w http.ResponseWriter, r *http.Request) {
	DeleteItem(w, r, "payment_records", mux.Vars(r)["id"])
}

// ─── Heartbeat & License ────────────────────────────────

func Heartbeat(w http.ResponseWriter, r *http.Request) {
	var req struct {
		StoreID     string `json:"storeId"`
		DisplayID   string `json:"displayId"`
		LicenseKey  string `json:"licenseKey"`
		DeviceTime  string `json:"deviceTime"`
		AppVersion  string `json:"appVersion"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		respondError(w, http.StatusBadRequest, "Données invalides")
		return
	}

	var store struct {
		ID            string
		BackupEnabled bool
	}
	err := database.DB.QueryRow("SELECT id, backup_enabled FROM stores WHERE id = ?", req.StoreID).Scan(&store.ID, &store.BackupEnabled)
	if err != nil {
		respondError(w, http.StatusNotFound, "Boutique non trouvée")
		return
	}

	database.DB.Exec("UPDATE stores SET last_activity_at = NOW() WHERE id = ?", req.StoreID)

	var sub struct {
		IsActive  bool
		PlanType  int
		IsAnnual  bool
		ExpiryDate *time.Time
	}
	database.DB.QueryRow("SELECT is_active, plan_type, is_annual, expiry_date FROM subscriptions WHERE store_id = ?", req.StoreID).
		Scan(&sub.IsActive, &sub.PlanType, &sub.IsAnnual, &sub.ExpiryDate)

	graceDays := 7
	if sub.ExpiryDate != nil {
		daysLeft := sub.ExpiryDate.Sub(time.Now()).Hours() / 24
		if daysLeft > 30 {
			graceDays = 14
		} else if daysLeft > 7 {
			graceDays = 7
		} else {
			graceDays = 3
		}
	}

	respond(w, http.StatusOK, models.APIResponse{
		Success: true,
		Data: map[string]interface{}{
			"serverTime":  time.Now().Format(time.RFC3339),
			"isCloudUser": store.BackupEnabled,
			"graceDays":   graceDays,
			"expiresAt":   sub.ExpiryDate,
		},
	})
}

func RegisterLicense(w http.ResponseWriter, r *http.Request) {
	if c := middleware.ClaimsFrom(r); c == nil || c.Role != middleware.RoleAppAdmin {
		respondError(w, http.StatusForbidden, "Réservé à l'administration")
		return
	}
	var req struct {
		StoreID    string `json:"storeId"`
		DisplayID  string `json:"displayId"`
		StoreName  string `json:"storeName"`
		AdminPhone string `json:"adminPhone"`
		PlanType   int    `json:"planType"`
		IsAnnual   bool   `json:"isAnnual"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		respondError(w, http.StatusBadRequest, "Données invalides")
		return
	}

	var exists string
	database.DB.QueryRow("SELECT id FROM stores WHERE id = ?", req.StoreID).Scan(&exists)
	if exists == "" {
		respondError(w, http.StatusNotFound, "Boutique non trouvée")
		return
	}

	now := time.Now()
	var expiry time.Time
	if req.IsAnnual {
		expiry = now.AddDate(0, 6, 0)
	} else {
		expiry = now.AddDate(0, 1, 0)
	}

	licenseKey := generateLicenseKey()

	database.DB.Exec(`INSERT INTO subscriptions (id, store_id, is_active, plan_type, is_annual, start_date, expiry_date, last_payment_date, auto_renew)
		VALUES (UUID(), ?, TRUE, ?, ?, ?, ?, ?, TRUE)
		ON DUPLICATE KEY UPDATE is_active=TRUE, plan_type=?, is_annual=?, expiry_date=?, last_payment_date=?`,
		req.StoreID, req.PlanType, req.IsAnnual, now, expiry, now,
		req.PlanType, req.IsAnnual, expiry, now)

	respond(w, http.StatusOK, models.APIResponse{
		Success: true,
		Data: map[string]interface{}{
			"licenseKey": licenseKey,
			"serverTime": now.Format(time.RFC3339),
			"expiresAt":  expiry.Format(time.RFC3339),
		},
	})
}

func generateDisplayID() string {
	const chars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	b := make([]byte, 4)
	for i := range b {
		b[i] = chars[time.Now().UnixNano()%int64(len(chars))]
		time.Sleep(1 * time.Nanosecond)
	}
	return "GB-" + string(b)
}

func generateLicenseKey() string {
	const chars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	b := make([]byte, 16)
	for i := range b {
		b[i] = chars[time.Now().UnixNano()%int64(len(chars))]
		time.Sleep(1 * time.Nanosecond)
	}
	return string(b[:4]) + "-" + string(b[4:8]) + "-" + string(b[8:12]) + "-" + string(b[12:16])
}

// ─── License System ─────────────────────────────────────

func ActivateLicense(w http.ResponseWriter, r *http.Request) {
	if c := middleware.ClaimsFrom(r); c == nil || c.Role != middleware.RoleAppAdmin {
		respondError(w, http.StatusForbidden, "Réservé à l'administration")
		return
	}
	var req struct {
		StoreID   string `json:"storeId"`
		DisplayID string `json:"displayId"`
		PlanType  int    `json:"planType"`
		IsAnnual  bool   `json:"isAnnual"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		respondError(w, http.StatusBadRequest, "Données invalides")
		return
	}

	var store struct {
		ID string
	}
	err := database.DB.QueryRow("SELECT id FROM stores WHERE id = ?", req.StoreID).Scan(&store.ID)
	if err != nil {
		respondError(w, http.StatusNotFound, "Boutique non trouvée")
		return
	}

	now := time.Now()
	var expiry time.Time
	if req.IsAnnual {
		expiry = now.AddDate(0, 6, 0)
	} else {
		expiry = now.AddDate(0, 1, 0)
	}

	signature := generateLicenseSignature(req.StoreID, expiry)

	database.DB.Exec(`INSERT INTO subscriptions (id, store_id, is_active, plan_type, is_annual, start_date, expiry_date, last_payment_date, auto_renew)
		VALUES (UUID(), ?, TRUE, ?, ?, ?, ?, ?, TRUE)
		ON DUPLICATE KEY UPDATE is_active=TRUE, plan_type=?, is_annual=?, expiry_date=?, last_payment_date=?`,
		req.StoreID, req.PlanType, req.IsAnnual, now, expiry, now,
		req.PlanType, req.IsAnnual, expiry, now)

	database.DB.Exec("UPDATE stores SET last_activity_at = NOW() WHERE id = ?", req.StoreID)

	respond(w, http.StatusOK, models.APIResponse{
		Success: true,
		Data: map[string]interface{}{
			"token": map[string]interface{}{
				"storeId":        req.StoreID,
				"displayId":      req.DisplayID,
				"activationDate": now.Format(time.RFC3339),
				"expirationDate": expiry.Format(time.RFC3339),
				"signature":      signature,
				"planType":       req.PlanType,
				"isAnnual":       req.IsAnnual,
			},
		},
	})
}

func VerifyLicense(w http.ResponseWriter, r *http.Request) {
	var req struct {
		StoreID   string `json:"storeId"`
		DisplayID string `json:"displayId"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		respondError(w, http.StatusBadRequest, "Données invalides")
		return
	}

	var sub struct {
		IsActive   bool
		PlanType   int
		IsAnnual   bool
		StartDate  *time.Time
		ExpiryDate *time.Time
	}
	err := database.DB.QueryRow("SELECT is_active, plan_type, is_annual, start_date, expiry_date FROM subscriptions WHERE store_id = ?", req.StoreID).
		Scan(&sub.IsActive, &sub.PlanType, &sub.IsAnnual, &sub.StartDate, &sub.ExpiryDate)
	if err != nil {
		respondError(w, http.StatusNotFound, "Abonnement non trouvé")
		return
	}

	if sub.ExpiryDate != nil && sub.ExpiryDate.After(time.Now()) && sub.IsActive {
		signature := generateLicenseSignature(req.StoreID, *sub.ExpiryDate)
		respond(w, http.StatusOK, models.APIResponse{
			Success: true,
			Data: map[string]interface{}{
				"token": map[string]interface{}{
					"storeId":        req.StoreID,
					"displayId":      req.DisplayID,
					"activationDate": sub.StartDate.Format(time.RFC3339),
					"expirationDate": sub.ExpiryDate.Format(time.RFC3339),
					"signature":      signature,
					"planType":       sub.PlanType,
					"isAnnual":       sub.IsAnnual,
				},
			},
		})
		return
	}

	respondError(w, http.StatusForbidden, "Abonnement expiré")
}

func OfflineActivate(w http.ResponseWriter, r *http.Request) {
	var req struct {
		ActivationCode string `json:"activationCode"`
		StoreID        string `json:"storeId"`
		DisplayID      string `json:"displayId"`
	}
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		respondError(w, http.StatusBadRequest, "Données invalides")
		return
	}

	if len(req.ActivationCode) != 19 {
		respondError(w, http.StatusBadRequest, "Format de code invalide")
		return
	}

	var code struct {
		ID        string
		StoreID   string
		PlanType  int
		IsAnnual  bool
		Used      bool
		ExpiresAt time.Time
	}
	err := database.DB.QueryRow("SELECT id, store_id, plan_type, is_annual, used, expires_at FROM activation_codes WHERE code = ?", req.ActivationCode).
		Scan(&code.ID, &code.StoreID, &code.PlanType, &code.IsAnnual, &code.Used, &code.ExpiresAt)
	if err != nil {
		respondError(w, http.StatusNotFound, "Code d'activation invalide")
		return
	}

	if code.Used {
		respondError(w, http.StatusForbidden, "Code d'activation déjà utilisé")
		return
	}

	if time.Now().After(code.ExpiresAt) {
		respondError(w, http.StatusForbidden, "Code d'activation expiré")
		return
	}

	now := time.Now()
	var expiry time.Time
	if code.IsAnnual {
		expiry = now.AddDate(0, 6, 0)
	} else {
		expiry = now.AddDate(0, 1, 0)
	}

	signature := generateLicenseSignature(req.StoreID, expiry)

	database.DB.Exec("UPDATE activation_codes SET used = TRUE, used_at = NOW(), used_by = ? WHERE id = ?", req.StoreID, code.ID)

	database.DB.Exec(`INSERT INTO subscriptions (id, store_id, is_active, plan_type, is_annual, start_date, expiry_date, last_payment_date, auto_renew)
		VALUES (UUID(), ?, TRUE, ?, ?, ?, ?, ?, TRUE)
		ON DUPLICATE KEY UPDATE is_active=TRUE, plan_type=?, is_annual=?, expiry_date=?, last_payment_date=?`,
		req.StoreID, code.PlanType, code.IsAnnual, now, expiry, now,
		code.PlanType, code.IsAnnual, expiry, now)

	database.DB.Exec("UPDATE stores SET last_activity_at = NOW() WHERE id = ?", req.StoreID)

	respond(w, http.StatusOK, models.APIResponse{
		Success: true,
		Data: map[string]interface{}{
			"token": map[string]interface{}{
				"storeId":        req.StoreID,
				"displayId":      req.DisplayID,
				"activationDate": now.Format(time.RFC3339),
				"expirationDate": expiry.Format(time.RFC3339),
				"signature":      signature,
				"planType":       code.PlanType,
				"isAnnual":       code.IsAnnual,
			},
		},
	})
}

func generateLicenseSignature(storeID string, expiry time.Time) string {
	secretKey := "gb-license-secret-2026"
	data := fmt.Sprintf("%s:%d:%s", storeID, expiry.Unix(), secretKey)
	hash := sha256.Sum256([]byte(data))
	return fmt.Sprintf("%x", hash)[:32]
}
