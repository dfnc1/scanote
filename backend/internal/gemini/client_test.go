package gemini

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"
)

func TestClientScanSuccessAndFencedJSON(t *testing.T) {
	cases := []struct {
		name     string
		rawText  string
		wantTit  string
		wantCont string
	}{
		{
			name:     "plain json",
			rawText:  `{"title":"Basis Data","content":"Normalisasi 1NF-3NF"}`,
			wantTit:  "Basis Data",
			wantCont: "Normalisasi 1NF-3NF",
		},
		{
			name:     "fenced json",
			rawText:  "```json\n{\"title\":\"Algoritma\",\"content\":\"Merge sort\"}\n```",
			wantTit:  "Algoritma",
			wantCont: "Merge sort",
		},
		{
			name:     "empty text",
			rawText:  `{"title":"","content":""}`,
			wantTit:  "",
			wantCont: "",
		},
	}

	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				if r.Header.Get("x-goog-api-key") != "test-key" {
					t.Errorf("missing api key header")
				}
				w.Header().Set("Content-Type", "application/json")
				_ = json.NewEncoder(w).Encode(map[string]any{
					"candidates": []any{
						map[string]any{
							"content": map[string]any{
								"parts": []any{
									map[string]any{"text": tc.rawText},
								},
							},
						},
					},
				})
			}))
			defer srv.Close()

			c := NewClient("test-key", "gemini-flash-latest")
			c.BaseURL = srv.URL

			res, err := c.Scan(context.Background(), []byte("fake-jpeg"), "image/jpeg")
			if err != nil {
				t.Fatalf("unexpected error: %v", err)
			}
			if res.Title != tc.wantTit || res.Content != tc.wantCont {
				t.Fatalf("got %+v, want title=%q content=%q", res, tc.wantTit, tc.wantCont)
			}
		})
	}
}

func TestClientScanErrors(t *testing.T) {
	t.Run("missing api key", func(t *testing.T) {
		c := NewClient("", "")
		_, err := c.Scan(context.Background(), []byte("x"), "image/jpeg")
		if !errors.Is(err, ErrUpstream) {
			t.Fatalf("got %v, want ErrUpstream", err)
		}
	})

	t.Run("rate limited", func(t *testing.T) {
		srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			w.WriteHeader(http.StatusTooManyRequests)
		}))
		defer srv.Close()

		c := NewClient("test-key", "")
		c.BaseURL = srv.URL
		_, err := c.Scan(context.Background(), []byte("x"), "image/jpeg")
		if !errors.Is(err, ErrRateLimited) {
			t.Fatalf("got %v, want ErrRateLimited", err)
		}
	})

	t.Run("upstream 500", func(t *testing.T) {
		srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			w.WriteHeader(http.StatusInternalServerError)
		}))
		defer srv.Close()

		c := NewClient("test-key", "")
		c.BaseURL = srv.URL
		_, err := c.Scan(context.Background(), []byte("x"), "image/jpeg")
		if !errors.Is(err, ErrUpstream) {
			t.Fatalf("got %v, want ErrUpstream", err)
		}
	})

	t.Run("timeout", func(t *testing.T) {
		srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			time.Sleep(150 * time.Millisecond)
			w.WriteHeader(http.StatusOK)
		}))
		defer srv.Close()

		c := NewClient("test-key", "")
		c.BaseURL = srv.URL
		c.HTTPClient = &http.Client{Timeout: 30 * time.Millisecond}
		_, err := c.Scan(context.Background(), []byte("x"), "image/jpeg")
		if !errors.Is(err, ErrTimeout) {
			t.Fatalf("got %v, want ErrTimeout", err)
		}
	})
}
