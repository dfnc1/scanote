package handlers

import (
	"database/sql"
	"encoding/json"
	"errors"
	"log"
	"net/http"
	"net/mail"
	"strconv"
	"strings"
	"time"

	"backend/internal/models"

	"github.com/golang-jwt/jwt/v5"
	"golang.org/x/crypto/bcrypt"
)

type AuthHandler struct {
	DB        *sql.DB
	JWTSecret []byte
}

func NewAuthHandler(db *sql.DB, jwtSecret []byte) *AuthHandler {
	return &AuthHandler{
		DB:        db,
		JWTSecret: jwtSecret,
	}
}

type registerRequest struct {
	Name     string `json:"name"`
	Email    string `json:"email"`
	Password string `json:"password"`
}

type loginRequest struct {
	Email    string `json:"email"`
	Password string `json:"password"`
}

type authResponse struct {
	Token string      `json:"token"`
	User  models.User `json:"user"`
}

func (h *AuthHandler) Register(w http.ResponseWriter, r *http.Request) {
	r.Body = http.MaxBytesReader(w, r.Body, 1<<20)

	var req registerRequest
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		WriteError(w, http.StatusBadRequest, "Format data tidak valid")
		return
	}

	name := strings.TrimSpace(req.Name)
	email := strings.ToLower(strings.TrimSpace(req.Email))

	if name == "" {
		WriteError(w, http.StatusBadRequest, "Nama wajib diisi")
		return
	}
	if !isValidEmail(email) {
		WriteError(w, http.StatusBadRequest, "Format email tidak valid")
		return
	}
	if len(req.Password) < 8 {
		WriteError(w, http.StatusBadRequest, "Password minimal 8 karakter")
		return
	}
	if len([]byte(req.Password)) > 72 {
		WriteError(w, http.StatusBadRequest, "Password maksimal 72 karakter")
		return
	}

	hash, err := bcrypt.GenerateFromPassword([]byte(req.Password), bcrypt.DefaultCost)
	if err != nil {
		log.Printf("gagal hash password: %v", err)
		WriteError(w, http.StatusInternalServerError, "Terjadi kesalahan pada server")
		return
	}

	res, err := h.DB.ExecContext(
		r.Context(),
		`INSERT INTO users (name, email, password_hash) VALUES (?, ?, ?)`,
		name, email, string(hash),
	)
	if err != nil {
		if strings.Contains(err.Error(), "UNIQUE constraint failed") {
			WriteError(w, http.StatusConflict, "Email sudah terdaftar")
			return
		}
		log.Printf("gagal menyimpan user baru: %v", err)
		WriteError(w, http.StatusInternalServerError, "Terjadi kesalahan pada server")
		return
	}

	userID, err := res.LastInsertId()
	if err != nil {
		log.Printf("gagal mengambil id user: %v", err)
		WriteError(w, http.StatusInternalServerError, "Terjadi kesalahan pada server")
		return
	}

	token, err := h.generateToken(userID)
	if err != nil {
		log.Printf("gagal membuat token JWT: %v", err)
		WriteError(w, http.StatusInternalServerError, "Terjadi kesalahan pada server")
		return
	}

	WriteJSON(w, http.StatusCreated, authResponse{
		Token: token,
		User: models.User{
			ID:    userID,
			Name:  name,
			Email: email,
		},
	})
}

func (h *AuthHandler) Login(w http.ResponseWriter, r *http.Request) {
	r.Body = http.MaxBytesReader(w, r.Body, 1<<20)

	var req loginRequest
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		WriteError(w, http.StatusBadRequest, "Format data tidak valid")
		return
	}

	email := strings.ToLower(strings.TrimSpace(req.Email))
	if email == "" || req.Password == "" {
		WriteError(w, http.StatusBadRequest, "Email dan password wajib diisi")
		return
	}

	var user models.User
	err := h.DB.QueryRowContext(
		r.Context(),
		`SELECT id, name, email, password_hash FROM users WHERE email = ?`,
		email,
	).Scan(&user.ID, &user.Name, &user.Email, &user.PasswordHash)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			WriteError(w, http.StatusUnauthorized, "Email atau password salah")
			return
		}
		log.Printf("gagal membaca user: %v", err)
		WriteError(w, http.StatusInternalServerError, "Terjadi kesalahan pada server")
		return
	}

	if err := bcrypt.CompareHashAndPassword([]byte(user.PasswordHash), []byte(req.Password)); err != nil {
		WriteError(w, http.StatusUnauthorized, "Email atau password salah")
		return
	}

	token, err := h.generateToken(user.ID)
	if err != nil {
		log.Printf("gagal membuat token JWT: %v", err)
		WriteError(w, http.StatusInternalServerError, "Terjadi kesalahan pada server")
		return
	}

	WriteJSON(w, http.StatusOK, authResponse{
		Token: token,
		User:  user,
	})
}

func (h *AuthHandler) generateToken(userID int64) (string, error) {
	now := time.Now()
	claims := jwt.RegisteredClaims{
		Subject:   strconv.FormatInt(userID, 10),
		IssuedAt:  jwt.NewNumericDate(now),
		ExpiresAt: jwt.NewNumericDate(now.Add(24 * time.Hour)),
	}
	token := jwt.NewWithClaims(jwt.SigningMethodHS256, claims)
	return token.SignedString(h.JWTSecret)
}

func isValidEmail(email string) bool {
	addr, err := mail.ParseAddress(email)
	if err != nil || addr.Address != email {
		return false
	}
	parts := strings.Split(email, "@")
	if len(parts) != 2 || parts[0] == "" {
		return false
	}
	domain := parts[1]
	return strings.Contains(domain, ".") &&
		!strings.HasPrefix(domain, ".") &&
		!strings.HasSuffix(domain, ".") &&
		!strings.Contains(domain, "..")
}
