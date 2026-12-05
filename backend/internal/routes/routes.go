package routes

import (
	"database/sql"
	"net/http"

	"backend/internal/handlers"
	"backend/internal/middleware"
)

func Register(mux *http.ServeMux, db *sql.DB, jwtSecret []byte, scanner handlers.Scanner) {
	authHandler := handlers.NewAuthHandler(db, jwtSecret)
	noteHandler := handlers.NewNoteHandler(db)
	scanHandler := handlers.NewScanHandler(scanner)

	protect := func(h http.HandlerFunc) http.Handler {
		return middleware.RequireAuth(jwtSecret, h)
	}

	mux.HandleFunc("GET /api/health", func(w http.ResponseWriter, r *http.Request) {
		handlers.WriteJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	})

	mux.HandleFunc("POST /api/auth/register", authHandler.Register)
	mux.HandleFunc("POST /api/auth/login", authHandler.Login)

	mux.Handle("POST /api/scan", protect(scanHandler.Scan))
	mux.Handle("GET /api/notes", protect(noteHandler.List))
	mux.Handle("POST /api/notes", protect(noteHandler.Create))
	mux.Handle("GET /api/notes/{id}", protect(noteHandler.GetByID))
	mux.Handle("PUT /api/notes/{id}", protect(noteHandler.Update))
	mux.Handle("DELETE /api/notes/{id}", protect(noteHandler.Delete))
}
