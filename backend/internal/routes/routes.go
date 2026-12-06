package routes

import (
	"database/sql"
	"net/http"
	"time"

	"backend/internal/handlers"
	"backend/internal/middleware"
)

func Register(mux *http.ServeMux, db *sql.DB, jwtSecret []byte, scanner handlers.Scanner) {
	authHandler := handlers.NewAuthHandler(db, jwtSecret)
	noteHandler := handlers.NewNoteHandler(db)
	scanHandler := handlers.NewScanHandler(scanner)

	authLimiter := middleware.NewRateLimiter(20, time.Minute)
	scanLimiter := middleware.NewRateLimiter(15, time.Minute)

	protect := func(h http.HandlerFunc) http.Handler {
		return middleware.RequireAuth(jwtSecret, h)
	}

	mux.HandleFunc("GET /api/health", func(w http.ResponseWriter, r *http.Request) {
		handlers.WriteJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	})

	mux.Handle("POST /api/auth/register", authLimiter.Wrap(http.HandlerFunc(authHandler.Register)))
	mux.Handle("POST /api/auth/login", authLimiter.Wrap(http.HandlerFunc(authHandler.Login)))

	mux.Handle("POST /api/scan", scanLimiter.Wrap(protect(scanHandler.Scan)))
	mux.Handle("GET /api/notes", protect(noteHandler.List))
	mux.Handle("POST /api/notes", protect(noteHandler.Create))
	mux.Handle("GET /api/notes/{id}", protect(noteHandler.GetByID))
	mux.Handle("PUT /api/notes/{id}", protect(noteHandler.Update))
	mux.Handle("DELETE /api/notes/{id}", protect(noteHandler.Delete))
}
