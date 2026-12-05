package routes

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"backend/internal/database"
	"backend/internal/gemini"
)

type stubScanner struct {
	result gemini.ScanResult
	err    error
}

func (s *stubScanner) Scan(_ context.Context, _ []byte, _ string) (gemini.ScanResult, error) {
	return s.result, s.err
}

func setupTestMux(t *testing.T, scanner *stubScanner) *http.ServeMux {
	t.Helper()
	dbPath := filepath.Join(t.TempDir(), "test.db")
	db, err := database.InitDB(dbPath)
	if err != nil {
		t.Fatalf("init db: %v", err)
	}
	t.Cleanup(func() { _ = db.Close() })

	mux := http.NewServeMux()
	Register(mux, db, []byte("test-secret-key-minimum-32-chars-long"), scanner)
	return mux
}

func doJSON(t *testing.T, mux *http.ServeMux, method, path, token string, body any) *httptest.ResponseRecorder {
	t.Helper()
	var buf bytes.Buffer
	if body != nil {
		if err := json.NewEncoder(&buf).Encode(body); err != nil {
			t.Fatalf("encode body: %v", err)
		}
	}
	req := httptest.NewRequest(method, path, &buf)
	req.Header.Set("Content-Type", "application/json")
	if token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}
	rec := httptest.NewRecorder()
	mux.ServeHTTP(rec, req)
	return rec
}

func registerUser(t *testing.T, mux *http.ServeMux, name, email, password string) (string, int64) {
	t.Helper()
	rec := doJSON(t, mux, http.MethodPost, "/api/auth/register", "", map[string]string{
		"name":     name,
		"email":    email,
		"password": password,
	})
	if rec.Code != http.StatusCreated {
		t.Fatalf("register status = %d, body = %s", rec.Code, rec.Body.String())
	}
	var resp struct {
		Token string `json:"token"`
		User  struct {
			ID int64 `json:"id"`
		} `json:"user"`
	}
	if err := json.Unmarshal(rec.Body.Bytes(), &resp); err != nil {
		t.Fatalf("decode register: %v", err)
	}
	return resp.Token, resp.User.ID
}

func TestHealthAndAuthFlow(t *testing.T) {
	mux := setupTestMux(t, &stubScanner{})

	rec := doJSON(t, mux, http.MethodGet, "/api/health", "", nil)
	if rec.Code != http.StatusOK || rec.Body.String() != `{"status":"ok"}` {
		t.Fatalf("health = %d %s", rec.Code, rec.Body.String())
	}

	bad := doJSON(t, mux, http.MethodPost, "/api/auth/register", "", map[string]string{
		"name": "", "email": "invalid", "password": "123",
	})
	if bad.Code != http.StatusBadRequest {
		t.Fatalf("invalid register = %d, want 400", bad.Code)
	}

	token, _ := registerUser(t, mux, "Rani", "Rani@Mail.com", "rahasia123")
	if token == "" {
		t.Fatal("empty token")
	}

	dup := doJSON(t, mux, http.MethodPost, "/api/auth/register", "", map[string]string{
		"name": "Rani", "email": "rani@mail.com", "password": "rahasia123",
	})
	if dup.Code != http.StatusConflict {
		t.Fatalf("duplicate register = %d, want 409", dup.Code)
	}

	wrong := doJSON(t, mux, http.MethodPost, "/api/auth/login", "", map[string]string{
		"email": "rani@mail.com", "password": "salah",
	})
	if wrong.Code != http.StatusUnauthorized {
		t.Fatalf("wrong password = %d, want 401", wrong.Code)
	}

	ok := doJSON(t, mux, http.MethodPost, "/api/auth/login", "", map[string]string{
		"email": "rani@mail.com", "password": "rahasia123",
	})
	if ok.Code != http.StatusOK {
		t.Fatalf("login = %d %s", ok.Code, ok.Body.String())
	}
	if strings.Contains(ok.Body.String(), "password") {
		t.Fatalf("password hash leaked in response: %s", ok.Body.String())
	}
}

func TestNotesCRUDAndUserIsolation(t *testing.T) {
	mux := setupTestMux(t, &stubScanner{})

	unauth := doJSON(t, mux, http.MethodGet, "/api/notes", "", nil)
	if unauth.Code != http.StatusUnauthorized {
		t.Fatalf("no token = %d, want 401", unauth.Code)
	}

	badTok := doJSON(t, mux, http.MethodGet, "/api/notes", "not-a-jwt", nil)
	if badTok.Code != http.StatusUnauthorized {
		t.Fatalf("bad token = %d, want 401", badTok.Code)
	}

	tokenA, _ := registerUser(t, mux, "Rani", "rani@mail.com", "rahasia123")
	tokenB, _ := registerUser(t, mux, "Budi", "budi@mail.com", "rahasia123")

	emptyList := doJSON(t, mux, http.MethodGet, "/api/notes", tokenA, nil)
	if emptyList.Code != http.StatusOK || emptyList.Body.String() != `{"notes":[]}` {
		t.Fatalf("empty list = %d %s", emptyList.Code, emptyList.Body.String())
	}

	invalidNote := doJSON(t, mux, http.MethodPost, "/api/notes", tokenA, map[string]string{
		"title": "", "content": "isi",
	})
	if invalidNote.Code != http.StatusBadRequest {
		t.Fatalf("empty title = %d, want 400", invalidNote.Code)
	}

	longTitle := doJSON(t, mux, http.MethodPost, "/api/notes", tokenA, map[string]string{
		"title": strings.Repeat("a", 101), "content": "isi",
	})
	if longTitle.Code != http.StatusBadRequest {
		t.Fatalf("long title = %d, want 400", longTitle.Code)
	}

	create1 := doJSON(t, mux, http.MethodPost, "/api/notes", tokenA, map[string]string{
		"title": "Catatan Basis Data", "content": "Normalisasi mengurangi redundansi",
	})
	if create1.Code != http.StatusCreated {
		t.Fatalf("create1 = %d %s", create1.Code, create1.Body.String())
	}
	var note1 struct {
		ID        int64  `json:"id"`
		Title     string `json:"title"`
		Content   string `json:"content"`
		CreatedAt string `json:"created_at"`
	}
	if err := json.Unmarshal(create1.Body.Bytes(), &note1); err != nil {
		t.Fatalf("decode note1: %v", err)
	}
	if !strings.HasSuffix(note1.CreatedAt, "+07:00") {
		t.Fatalf("created_at = %q, want +07:00 timezone", note1.CreatedAt)
	}
	if _, err := time.Parse(time.RFC3339, note1.CreatedAt); err != nil {
		t.Fatalf("created_at not RFC3339: %v", err)
	}

	create2 := doJSON(t, mux, http.MethodPost, "/api/notes", tokenA, map[string]string{
		"title": "Jaringan Komputer", "content": "OSI Layer 7",
	})
	if create2.Code != http.StatusCreated {
		t.Fatalf("create2 = %d", create2.Code)
	}

	search := doJSON(t, mux, http.MethodGet, "/api/notes?q=NORMALISASI", tokenA, nil)
	if search.Code != http.StatusOK {
		t.Fatalf("search = %d", search.Code)
	}
	var listResp struct {
		Notes []struct {
			ID    int64  `json:"id"`
			Title string `json:"title"`
		} `json:"notes"`
	}
	if err := json.Unmarshal(search.Body.Bytes(), &listResp); err != nil {
		t.Fatalf("decode search: %v", err)
	}
	if len(listResp.Notes) != 1 || listResp.Notes[0].ID != note1.ID {
		t.Fatalf("search got %+v, want only note %d", listResp.Notes, note1.ID)
	}

	otherList := doJSON(t, mux, http.MethodGet, "/api/notes", tokenB, nil)
	if otherList.Body.String() != `{"notes":[]}` {
		t.Fatalf("user B saw user A notes: %s", otherList.Body.String())
	}
	otherGet := doJSON(t, mux, http.MethodGet, fmt.Sprintf("/api/notes/%d", note1.ID), tokenB, nil)
	if otherGet.Code != http.StatusNotFound {
		t.Fatalf("user B GET = %d, want 404", otherGet.Code)
	}
	otherPut := doJSON(t, mux, http.MethodPut, fmt.Sprintf("/api/notes/%d", note1.ID), tokenB, map[string]string{
		"title": "Hacked", "content": "Hacked",
	})
	if otherPut.Code != http.StatusNotFound {
		t.Fatalf("user B PUT = %d, want 404", otherPut.Code)
	}
	otherDel := doJSON(t, mux, http.MethodDelete, fmt.Sprintf("/api/notes/%d", note1.ID), tokenB, nil)
	if otherDel.Code != http.StatusNotFound {
		t.Fatalf("user B DELETE = %d, want 404", otherDel.Code)
	}

	upd := doJSON(t, mux, http.MethodPut, fmt.Sprintf("/api/notes/%d", note1.ID), tokenA, map[string]string{
		"title": "Basis Data Lanjut", "content": "Normalisasi dan indeks",
	})
	if upd.Code != http.StatusOK || !strings.Contains(upd.Body.String(), "Basis Data Lanjut") {
		t.Fatalf("update = %d %s", upd.Code, upd.Body.String())
	}

	del := doJSON(t, mux, http.MethodDelete, fmt.Sprintf("/api/notes/%d", note1.ID), tokenA, nil)
	if del.Code != http.StatusOK || del.Body.String() != `{"message":"Catatan dihapus"}` {
		t.Fatalf("delete = %d %s", del.Code, del.Body.String())
	}

	afterDel := doJSON(t, mux, http.MethodGet, fmt.Sprintf("/api/notes/%d", note1.ID), tokenA, nil)
	if afterDel.Code != http.StatusNotFound {
		t.Fatalf("get after delete = %d, want 404", afterDel.Code)
	}
}

func doMultipartScan(t *testing.T, mux *http.ServeMux, token, fieldName, fileName string, content []byte) *httptest.ResponseRecorder {
	t.Helper()
	var buf bytes.Buffer
	mw := multipart.NewWriter(&buf)
	if fieldName != "" {
		part, err := mw.CreateFormFile(fieldName, fileName)
		if err != nil {
			t.Fatalf("create form file: %v", err)
		}
		if _, err := part.Write(content); err != nil {
			t.Fatalf("write part: %v", err)
		}
	}
	_ = mw.Close()

	req := httptest.NewRequest(http.MethodPost, "/api/scan", &buf)
	req.Header.Set("Content-Type", mw.FormDataContentType())
	if token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}
	rec := httptest.NewRecorder()
	mux.ServeHTTP(rec, req)
	return rec
}

func TestScanEndpoint(t *testing.T) {
	scanner := &stubScanner{
		result: gemini.ScanResult{Title: "Catatan Kuliah", Content: "Isi catatan"},
	}
	mux := setupTestMux(t, scanner)
	token, _ := registerUser(t, mux, "Rani", "rani@mail.com", "rahasia123")

	jpegHeader := []byte{0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 'J', 'F', 'I', 'F', 0x00}
	pngHeader := []byte{0x89, 'P', 'N', 'G', '\r', '\n', 0x1A, '\n', 0, 0, 0, 0}

	if rec := doMultipartScan(t, mux, "", "image", "a.jpg", jpegHeader); rec.Code != http.StatusUnauthorized {
		t.Fatalf("unauth scan = %d, want 401", rec.Code)
	}
	if rec := doMultipartScan(t, mux, token, "", "", nil); rec.Code != http.StatusBadRequest {
		t.Fatalf("missing image = %d, want 400", rec.Code)
	}
	if rec := doMultipartScan(t, mux, token, "image", "notes.txt", []byte("plain text file")); rec.Code != http.StatusUnsupportedMediaType {
		t.Fatalf("wrong mime = %d, want 415", rec.Code)
	}

	oversized := append(append([]byte{}, jpegHeader...), make([]byte, 5<<20)...)
	if rec := doMultipartScan(t, mux, token, "image", "big.jpg", oversized); rec.Code != http.StatusRequestEntityTooLarge {
		t.Fatalf("oversized = %d, want 413", rec.Code)
	}

	okJpeg := doMultipartScan(t, mux, token, "image", "a.jpg", jpegHeader)
	if okJpeg.Code != http.StatusOK || !strings.Contains(okJpeg.Body.String(), `"Catatan Kuliah"`) {
		t.Fatalf("jpeg scan = %d %s", okJpeg.Code, okJpeg.Body.String())
	}

	okPng := doMultipartScan(t, mux, token, "image", "a.png", pngHeader)
	if okPng.Code != http.StatusOK {
		t.Fatalf("png scan = %d %s", okPng.Code, okPng.Body.String())
	}

	scanner.err = gemini.ErrRateLimited
	if rec := doMultipartScan(t, mux, token, "image", "a.jpg", jpegHeader); rec.Code != http.StatusTooManyRequests {
		t.Fatalf("rate limit = %d, want 429", rec.Code)
	}

	scanner.err = gemini.ErrTimeout
	if rec := doMultipartScan(t, mux, token, "image", "a.jpg", jpegHeader); rec.Code != http.StatusGatewayTimeout {
		t.Fatalf("timeout = %d, want 504", rec.Code)
	}

	scanner.err = gemini.ErrUpstream
	if rec := doMultipartScan(t, mux, token, "image", "a.jpg", jpegHeader); rec.Code != http.StatusBadGateway {
		t.Fatalf("upstream = %d, want 502", rec.Code)
	}
}
