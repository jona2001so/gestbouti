package database

import (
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
		log.Fatal("Erreur de connexion à MySQL:", err)
	}

	DB.SetMaxOpenConns(25)
	DB.SetMaxIdleConns(5)
	DB.SetConnMaxLifetime(5 * time.Minute)

	if err = DB.Ping(); err != nil {
		log.Fatal("MySQL inaccessible:", err)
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

func getDSN() string {
	host := getEnv("DB_HOST", "localhost")
	port := getEnv("DB_PORT", "3306")
	user := getEnv("DB_USER", "root")
	password := getEnv("DB_PASSWORD", "")
	dbname := getEnv("DB_NAME", "gestboutique")

	return fmt.Sprintf("%s:%s@tcp(%s:%s)/%s?parseTime=true&charset=utf8mb4", user, password, host, port, dbname)
}

func getEnv(key, fallback string) string {
	if value, ok := os.LookupEnv(key); ok {
		return value
	}
	return fallback
}
