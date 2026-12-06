package handlers

import (
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"log"
	"net/http"
	"strconv"
	"strings"
	"time"
	"unicode/utf8"

	"backend/internal/middleware"
	"backend/internal/models"
)

var wibLocation = time.FixedZone("WIB", 7*3600)

type NoteHandler struct {
	DB *sql.DB
}

func NewNoteHandler(db *sql.DB) *NoteHandler {
	return &NoteHandler{DB: db}
}

type noteRequest struct {
	Title   string `json:"title"`
	Content string `json:"content"`
}

func (h *NoteHandler) List(w http.ResponseWriter, r *http.Request) {
	userID, ok := middleware.UserIDFromContext(r.Context())
	if !ok {
		WriteError(w, http.StatusUnauthorized, "Sesi berakhir, silakan masuk kembali")
		return
	}

	q := strings.TrimSpace(r.URL.Query().Get("q"))
	var (
		rows *sql.Rows
		err  error
	)

	if q == "" {
		rows, err = h.DB.QueryContext(
			r.Context(),
			`SELECT id, user_id, title, content, created_at FROM notes WHERE user_id = ? ORDER BY created_at DESC, id DESC`,
			userID,
		)
	} else {
		pattern := "%" + escapeLike(strings.ToLower(q)) + "%"
		rows, err = h.DB.QueryContext(
			r.Context(),
			`SELECT id, user_id, title, content, created_at FROM notes WHERE user_id = ? AND (LOWER(title) LIKE ? ESCAPE '\' OR LOWER(content) LIKE ? ESCAPE '\') ORDER BY created_at DESC, id DESC`,
			userID, pattern, pattern,
		)
	}
	if err != nil {
		log.Printf("gagal mengambil daftar catatan: %v", err)
		WriteError(w, http.StatusInternalServerError, "Terjadi kesalahan pada server")
		return
	}
	defer rows.Close()

	notes := make([]models.Note, 0)
	for rows.Next() {
		var n models.Note
		if err := rows.Scan(&n.ID, &n.UserID, &n.Title, &n.Content, &n.CreatedAt); err != nil {
			log.Printf("gagal membaca baris catatan: %v", err)
			WriteError(w, http.StatusInternalServerError, "Terjadi kesalahan pada server")
			return
		}
		n.CreatedAt = n.CreatedAt.In(wibLocation)
		notes = append(notes, n)
	}
	if err := rows.Err(); err != nil {
		log.Printf("gagal iterasi catatan: %v", err)
		WriteError(w, http.StatusInternalServerError, "Terjadi kesalahan pada server")
		return
	}

	WriteJSON(w, http.StatusOK, map[string][]models.Note{"notes": notes})
}

func (h *NoteHandler) Create(w http.ResponseWriter, r *http.Request) {
	userID, ok := middleware.UserIDFromContext(r.Context())
	if !ok {
		WriteError(w, http.StatusUnauthorized, "Sesi berakhir, silakan masuk kembali")
		return
	}

	title, content, errMsg := decodeAndValidateNote(w, r)
	if errMsg != "" {
		WriteError(w, http.StatusBadRequest, errMsg)
		return
	}

	res, err := h.DB.ExecContext(
		r.Context(),
		`INSERT INTO notes (user_id, title, content) VALUES (?, ?, ?)`,
		userID, title, content,
	)
	if err != nil {
		log.Printf("gagal menyimpan catatan: %v", err)
		WriteError(w, http.StatusInternalServerError, "Terjadi kesalahan pada server")
		return
	}

	noteID, err := res.LastInsertId()
	if err != nil {
		log.Printf("gagal mengambil id catatan: %v", err)
		WriteError(w, http.StatusInternalServerError, "Terjadi kesalahan pada server")
		return
	}

	note, err := h.findOwnedNote(r.Context(), noteID, userID)
	if err != nil {
		log.Printf("gagal membaca catatan baru: %v", err)
		WriteError(w, http.StatusInternalServerError, "Terjadi kesalahan pada server")
		return
	}

	WriteJSON(w, http.StatusCreated, note)
}

func (h *NoteHandler) GetByID(w http.ResponseWriter, r *http.Request) {
	userID, ok := middleware.UserIDFromContext(r.Context())
	if !ok {
		WriteError(w, http.StatusUnauthorized, "Sesi berakhir, silakan masuk kembali")
		return
	}

	noteID, ok := parseNoteID(r)
	if !ok {
		WriteError(w, http.StatusNotFound, "Catatan tidak ditemukan")
		return
	}

	note, err := h.findOwnedNote(r.Context(), noteID, userID)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			WriteError(w, http.StatusNotFound, "Catatan tidak ditemukan")
			return
		}
		log.Printf("gagal mengambil catatan: %v", err)
		WriteError(w, http.StatusInternalServerError, "Terjadi kesalahan pada server")
		return
	}

	WriteJSON(w, http.StatusOK, note)
}

func (h *NoteHandler) Update(w http.ResponseWriter, r *http.Request) {
	userID, ok := middleware.UserIDFromContext(r.Context())
	if !ok {
		WriteError(w, http.StatusUnauthorized, "Sesi berakhir, silakan masuk kembali")
		return
	}

	noteID, ok := parseNoteID(r)
	if !ok {
		WriteError(w, http.StatusNotFound, "Catatan tidak ditemukan")
		return
	}

	title, content, errMsg := decodeAndValidateNote(w, r)
	if errMsg != "" {
		WriteError(w, http.StatusBadRequest, errMsg)
		return
	}

	res, err := h.DB.ExecContext(
		r.Context(),
		`UPDATE notes SET title = ?, content = ? WHERE id = ? AND user_id = ?`,
		title, content, noteID, userID,
	)
	if err != nil {
		log.Printf("gagal mengubah catatan: %v", err)
		WriteError(w, http.StatusInternalServerError, "Terjadi kesalahan pada server")
		return
	}

	affected, err := res.RowsAffected()
	if err != nil {
		log.Printf("gagal mengecek baris terubah: %v", err)
		WriteError(w, http.StatusInternalServerError, "Terjadi kesalahan pada server")
		return
	}
	if affected == 0 {
		WriteError(w, http.StatusNotFound, "Catatan tidak ditemukan")
		return
	}

	note, err := h.findOwnedNote(r.Context(), noteID, userID)
	if err != nil {
		log.Printf("gagal membaca catatan terubah: %v", err)
		WriteError(w, http.StatusInternalServerError, "Terjadi kesalahan pada server")
		return
	}

	WriteJSON(w, http.StatusOK, note)
}

func (h *NoteHandler) Delete(w http.ResponseWriter, r *http.Request) {
	userID, ok := middleware.UserIDFromContext(r.Context())
	if !ok {
		WriteError(w, http.StatusUnauthorized, "Sesi berakhir, silakan masuk kembali")
		return
	}

	noteID, ok := parseNoteID(r)
	if !ok {
		WriteError(w, http.StatusNotFound, "Catatan tidak ditemukan")
		return
	}

	res, err := h.DB.ExecContext(
		r.Context(),
		`DELETE FROM notes WHERE id = ? AND user_id = ?`,
		noteID, userID,
	)
	if err != nil {
		log.Printf("gagal menghapus catatan: %v", err)
		WriteError(w, http.StatusInternalServerError, "Terjadi kesalahan pada server")
		return
	}

	affected, err := res.RowsAffected()
	if err != nil {
		log.Printf("gagal mengecek baris terhapus: %v", err)
		WriteError(w, http.StatusInternalServerError, "Terjadi kesalahan pada server")
		return
	}
	if affected == 0 {
		WriteError(w, http.StatusNotFound, "Catatan tidak ditemukan")
		return
	}

	WriteJSON(w, http.StatusOK, map[string]string{"message": "Catatan dihapus"})
}

func (h *NoteHandler) findOwnedNote(ctx context.Context, noteID, userID int64) (models.Note, error) {
	var note models.Note
	err := h.DB.QueryRowContext(
		ctx,
		`SELECT id, user_id, title, content, created_at FROM notes WHERE id = ? AND user_id = ?`,
		noteID, userID,
	).Scan(&note.ID, &note.UserID, &note.Title, &note.Content, &note.CreatedAt)
	if err != nil {
		return models.Note{}, err
	}
	note.CreatedAt = note.CreatedAt.In(wibLocation)
	return note, nil
}

func decodeAndValidateNote(w http.ResponseWriter, r *http.Request) (string, string, string) {
	r.Body = http.MaxBytesReader(w, r.Body, 1<<20)

	var req noteRequest
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		return "", "", "Format data tidak valid"
	}

	title := strings.TrimSpace(req.Title)
	content := strings.TrimSpace(req.Content)
	if title == "" {
		return "", "", "Judul wajib diisi"
	}
	if utf8.RuneCountInString(title) > 100 {
		return "", "", "Judul maksimal 100 karakter"
	}
	if content == "" {
		return "", "", "Isi catatan wajib diisi"
	}
	return title, content, ""
}

func parseNoteID(r *http.Request) (int64, bool) {
	id, err := strconv.ParseInt(r.PathValue("id"), 10, 64)
	return id, err == nil && id > 0
}

func escapeLike(s string) string {
	r := strings.NewReplacer(`\`, `\\`, `%`, `\%`, `_`, `\_`)
	return r.Replace(s)
}
