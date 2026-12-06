package main

import (
	"log"
	"net/http"
	"os"
	"time"

	"backend/internal/database"
	"backend/internal/gemini"
	"backend/internal/routes"

	"github.com/joho/godotenv"
)

func main() {
	_ = godotenv.Load()

	port := getEnv("PORT", "8080")
	dbPath := getEnv("DB_PATH", "scanote.db")
	jwtSecret := os.Getenv("JWT_SECRET")
	if jwtSecret == "" {
		log.Fatal("JWT_SECRET wajib diisi di environment atau file .env")
	}

	db, err := database.InitDB(dbPath)
	if err != nil {
		log.Fatalf("gagal inisialisasi database: %v", err)
	}
	defer db.Close()

	geminiClient := gemini.NewClient(os.Getenv("GEMINI_API_KEY"), getEnv("GEMINI_MODEL", "gemini-flash-latest"))

	mux := http.NewServeMux()
	routes.Register(mux, db, []byte(jwtSecret), geminiClient)

	server := &http.Server{
		Addr:              ":" + port,
		Handler:           mux,
		ReadHeaderTimeout: 10 * time.Second,
	}

	log.Printf("Server Scanote berjalan di http://localhost:%s", port)
	log.Fatal(server.ListenAndServe())
}

func getEnv(key, fallback string) string {
	if value := os.Getenv(key); value != "" {
		return value
	}
	return fallback
}
