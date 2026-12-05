package handlers

import (
	"context"
	"errors"
	"io"
	"log"
	"net/http"

	"backend/internal/gemini"
)

const maxImageSize = 5 << 20

type Scanner interface {
	Scan(ctx context.Context, imageBytes []byte, mimeType string) (gemini.ScanResult, error)
}

type ScanHandler struct {
	Scanner Scanner
}

func NewScanHandler(scanner Scanner) *ScanHandler {
	return &ScanHandler{Scanner: scanner}
}

func (h *ScanHandler) Scan(w http.ResponseWriter, r *http.Request) {
	r.Body = http.MaxBytesReader(w, r.Body, maxImageSize+(1<<20))

	if err := r.ParseMultipartForm(maxImageSize); err != nil {
		var maxErr *http.MaxBytesError
		if errors.As(err, &maxErr) {
			WriteError(w, http.StatusRequestEntityTooLarge, "Ukuran foto maksimal 5 MB")
			return
		}
		WriteError(w, http.StatusBadRequest, "Format unggahan tidak valid")
		return
	}
	if r.MultipartForm != nil {
		defer r.MultipartForm.RemoveAll()
	}

	file, _, err := r.FormFile("image")
	if err != nil {
		WriteError(w, http.StatusBadRequest, "Foto wajib diunggah")
		return
	}
	defer file.Close()

	imageBytes, err := io.ReadAll(io.LimitReader(file, maxImageSize+1))
	if err != nil {
		var maxErr *http.MaxBytesError
		if errors.As(err, &maxErr) {
			WriteError(w, http.StatusRequestEntityTooLarge, "Ukuran foto maksimal 5 MB")
			return
		}
		WriteError(w, http.StatusBadRequest, "Gagal membaca file foto")
		return
	}
	if len(imageBytes) == 0 {
		WriteError(w, http.StatusBadRequest, "Foto wajib diunggah")
		return
	}
	if len(imageBytes) > maxImageSize {
		WriteError(w, http.StatusRequestEntityTooLarge, "Ukuran foto maksimal 5 MB")
		return
	}

	mimeType := http.DetectContentType(imageBytes)
	if mimeType != "image/jpeg" && mimeType != "image/png" {
		WriteError(w, http.StatusUnsupportedMediaType, "Format foto harus JPEG atau PNG")
		return
	}

	if h.Scanner == nil {
		WriteError(w, http.StatusBadGateway, "Gagal membaca foto, coba lagi")
		return
	}

	result, err := h.Scanner.Scan(r.Context(), imageBytes, mimeType)
	if err != nil {
		switch {
		case errors.Is(err, gemini.ErrRateLimited):
			WriteError(w, http.StatusTooManyRequests, "Layanan AI sedang sibuk, coba lagi nanti")
		case errors.Is(err, gemini.ErrTimeout):
			WriteError(w, http.StatusGatewayTimeout, "Gagal membaca foto, coba lagi")
		default:
			log.Printf("gagal memindai foto via Gemini: %v", err)
			WriteError(w, http.StatusBadGateway, "Gagal membaca foto, coba lagi")
		}
		return
	}

	WriteJSON(w, http.StatusOK, result)
}
