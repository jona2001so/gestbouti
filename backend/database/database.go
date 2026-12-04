package database

import (
	"context"
	"database/sql"
	"fmt"
	"log"
	"os"
	"time"

	_ "github.com/go-sql-driver/mysql"
)

var DB *sql.DB

func Init() {
	dsn := getDSN()
	var err error
	DB, err = sql.Open("mysql", dsn)
	if err != nil {
		log.Fatal("Erreur d'initialisation MySQL:", err)
	}

	// Pool de connexions borné : évite d'épuiser les connexions du serveur
	// MySQL et de faire grimper la mémoire sous forte charge.
	DB.SetMaxOpenConns(15)
	DB.SetMaxIdleConns(5)
	DB.SetConnMaxLifetime(5 * time.Minute)
	DB.SetConnMaxIdleTime(2 * time.Minute)

	// MySQL peut démarrer légèrement après le backend (ex. après une coupure
	// de courant). On réessaie avec un backoff au lieu de planter aussitôt.
	deadline := time.Now().Add(60 * time.Second)
	for attempt := 1; ; attempt++ {
		ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
		err = DB.PingContext(ctx)
		cancel()
		if err == nil {
			break
		}
		if time.Now().After(deadline) {
			log.Fatalf("MySQL inaccessible après plusieurs tentatives: %v", err)
		}
		wait := time.Duration(attempt) * time.Second
		if wait > 10*time.Second {
			wait = 10 * time.Second
		}
		log.Printf("[DB] MySQL indisponible (tentative %d): %v — nouvelle tentative dans %s", attempt, err, wait)
		time.Sleep(wait)
	}

	ensureSchema()

	log.Println("Connecté à MySQL")
}

// ensureSchema applique les migrations idempotentes (création de tables /
// ajout de colonnes) au démarrage.
func ensureSchema() {
	// Table des codes de vérification email
	_, _ = DB.Exec(`CREATE TABLE IF NOT EXISTS verification_codes (
		id VARCHAR(36) PRIMARY KEY,
		email VARCHAR(255) NOT NULL,
		code VARCHAR(6) NOT NULL,
		purpose VARCHAR(50) DEFAULT 'signup',
		store_data TEXT,
		attempts INT DEFAULT 0,
		used BOOLEAN DEFAULT FALSE,
		expires_at DATETIME NOT NULL,
		created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
		INDEX idx_email (email),
		INDEX idx_code (code)
	)`)

	// is_verified (colonne ajoutée seulement si absente, compatible MySQL)
	if !columnExists("stores", "is_verified") {
		if _, err := DB.Exec(`ALTER TABLE stores ADD COLUMN is_verified BOOLEAN DEFAULT TRUE`); err != nil {
			log.Printf("[DB] ALTER stores.is_verified ignoré: %v", err)
		}
	}

	// Téléphone de la boutique (indicatif + numéro)
	ensureColumn("stores", "phone", "VARCHAR(50) DEFAULT NULL")

	// can_view_history (permission d'accès à l'historique pour les secrétaires)
	if !columnExists("secretaries", "can_view_history") {
		if _, err := DB.Exec(`ALTER TABLE secretaries ADD COLUMN can_view_history BOOLEAN DEFAULT FALSE`); err != nil {
			log.Printf("[DB] ALTER secretaries.can_view_history ignoré: %v", err)
		}
	}

	// Réglages applicatifs supplémentaires synchronisés en ligne
	ensureColumn("settings", "invoice_type", "VARCHAR(20) DEFAULT NULL")
	ensureColumn("settings", "ticket_width", "VARCHAR(10) DEFAULT NULL")
	ensureColumn("settings", "ticket_comment", "TEXT DEFAULT NULL")
	ensureColumn("settings", "auto_print", "VARCHAR(10) DEFAULT NULL")
	ensureColumn("settings", "printer_mac_address", "VARCHAR(64) DEFAULT NULL")
	ensureColumn("settings", "printer_name", "VARCHAR(255) DEFAULT NULL")
	ensureColumn("payment_records", "updated_at", "DATETIME DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP")

	// Unicité des logins (défense en profondeur). L'index unique n'est ajouté
	// que s'il n'existe pas déjà et s'il n'y a aucun doublon.
	ensureUniqueIndex("stores", "admin_login", "uq_admin_login", "admin_login")
	ensureUniqueIndex("secretaries", "login", "uq_login", "login")

	// Sessions d'appareils (limite de connexions par compte : admin=2, autres=1).
	// Chaque ligne représente un appareil connecté (device_id). Le plus ancien
	// est déconnecté quand la limite est dépassée.
	_, _ = DB.Exec(`CREATE TABLE IF NOT EXISTS sessions (
		id VARCHAR(36) PRIMARY KEY,
		account_type VARCHAR(10) NOT NULL,
		account_id VARCHAR(36) NOT NULL,
		store_id VARCHAR(36) NOT NULL,
		device_id VARCHAR(64) NOT NULL,
		token_hash CHAR(64) NOT NULL,
		created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
		last_seen_at DATETIME DEFAULT CURRENT_TIMESTAMP,
		UNIQUE KEY uq_account_device (account_type, account_id, device_id),
		INDEX idx_account (account_type, account_id),
		INDEX idx_token_hash (token_hash),
		INDEX idx_device (device_id),
		FOREIGN KEY (store_id) REFERENCES stores(id) ON DELETE CASCADE
	)`)

	// Sur les bases existantes (table créée avant la FK), on l'ajoute si
	// possible : les sessions orphelines sont d'abord nettoyées.
	DB.Exec(`DELETE FROM sessions WHERE store_id NOT IN (SELECT id FROM stores)`)
	ensureForeignKey("sessions", "fk_sessions_store", "store_id", "stores", "id", "CASCADE")

	// Table des tokens de réinitialisation de mot de passe
	_, _ = DB.Exec(`CREATE TABLE IF NOT EXISTS password_reset_tokens (
		id VARCHAR(36) PRIMARY KEY,
		email VARCHAR(255) NOT NULL,
		token VARCHAR(64) NOT NULL,
		used BOOLEAN DEFAULT FALSE,
		expires_at DATETIME NOT NULL,
		created_at DATETIME DEFAULT CURRENT_TIMESTAMP,
		INDEX idx_prt_email (email),
		INDEX idx_prt_token (token)
	)`)

	log.Println("[DB] Migrations appliquées")
}

func columnExists(table, col string) bool {
	var count int
	err := DB.QueryRow(
		"SELECT COUNT(*) FROM information_schema.COLUMNS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ? AND COLUMN_NAME = ?",
		table, col,
	).Scan(&count)
	if err != nil {
		return false
	}
	return count > 0
}

// ensureColumn ajoute une colonne seulement si elle n'existe pas déjà.
func ensureColumn(table, col, definition string) {
	if columnExists(table, col) {
		return
	}
	if _, err := DB.Exec("ALTER TABLE " + table + " ADD COLUMN " + col + " " + definition); err != nil {
		log.Printf("[DB] ALTER %s.%s ignoré: %v", table, col, err)
	}
}

// ensureForeignKey ajoute une contrainte de clé étrangère si elle n'existe
// pas déjà (et si aucune ligne orpheline ne bloque l'ALTER).
func ensureForeignKey(table, fkName, column, refTable, refColumn, onDelete string) {
	if foreignKeyExists(table, fkName) {
		return
	}
	var orphans int
	query := "SELECT COUNT(*) FROM " + table + " t LEFT JOIN " + refTable +
		" r ON t." + column + " = r." + refColumn + " WHERE r." + refColumn + " IS NULL"
	if err := DB.QueryRow(query).Scan(&orphans); err != nil || orphans > 0 {
		log.Printf("[DB] FK %s non ajoutée sur %s.%s (%d orphelin(s))", fkName, table, column, orphans)
		return
	}
	if _, err := DB.Exec("ALTER TABLE " + table + " ADD CONSTRAINT " + fkName +
		" FOREIGN KEY (" + column + ") REFERENCES " + refTable + "(" + refColumn +
		") ON DELETE " + onDelete); err != nil {
		log.Printf("[DB] FK %s non ajoutée: %v", fkName, err)
	}
}

func foreignKeyExists(table, fkName string) bool {
	var count int
	err := DB.QueryRow(
		"SELECT COUNT(*) FROM information_schema.TABLE_CONSTRAINTS WHERE CONSTRAINT_SCHEMA = DATABASE() AND TABLE_NAME = ? AND CONSTRAINT_NAME = ? AND CONSTRAINT_TYPE = 'FOREIGN KEY'",
		table, fkName,
	).Scan(&count)
	if err != nil {
		return false
	}
	return count > 0
}

// ensureUniqueIndex ajoute un index unique si aucun doublon n'existe déjà,
// pour éviter de faire échouer le démarrage sur des données historiques.
func ensureUniqueIndex(table, col, indexName, columnExpr string) {
	if uniqueIndexExists(table, indexName) {
		return
	}
	var dupes int
	if err := DB.QueryRow(
		"SELECT COUNT(*) FROM (SELECT "+columnExpr+" FROM "+table+" GROUP BY "+columnExpr+" HAVING COUNT(*) > 1) d",
	).Scan(&dupes); err != nil || dupes > 0 {
		log.Printf("[DB] Index unique %s non ajouté sur %s.%s : doublons existants", indexName, table, col)
		return
	}
	if _, err := DB.Exec(
		"ALTER TABLE "+table+" ADD UNIQUE INDEX "+indexName+" ("+columnExpr+")",
	); err != nil {
		log.Printf("[DB] Index unique %s non ajouté: %v", indexName, err)
	}
}

func uniqueIndexExists(table, indexName string) bool {
	var count int
	err := DB.QueryRow(
		"SELECT COUNT(*) FROM information_schema.STATISTICS WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ? AND INDEX_NAME = ?",
		table, indexName,
	).Scan(&count)
	if err != nil {
		return false
	}
	return count > 0
}

// Timeouts réseau stricts : si une coupure (courant/réseau) survient pendant
// un échange avec MySQL, l'opération échoue rapidement au lieu de bloquer le
// serveur et de retenir les verrous.
const (
	dsnDialTimeout  = "5s"
	dsnReadTimeout  = "30s"
	dsnWriteTimeout = "30s"
)

func getDSN() string {
	host := getEnv("DB_HOST", "localhost")
	port := getEnv("DB_PORT", "3306")
	user := getEnv("DB_USER", "root")
	password := getEnv("DB_PASSWORD", "")
	dbname := getEnv("DB_NAME", "gestboutique")

	return fmt.Sprintf(
		"%s:%s@tcp(%s:%s)/%s?parseTime=true&charset=utf8mb4&collation=utf8mb4_unicode_ci&timeout=%s&readTimeout=%s&writeTimeout=%s",
		user, password, host, port, dbname,
		dsnDialTimeout, dsnReadTimeout, dsnWriteTimeout,
	)
}

func getEnv(key, fallback string) string {
	if value, ok := os.LookupEnv(key); ok {
		return value
	}
	return fallback
}
