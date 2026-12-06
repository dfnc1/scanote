package gemini

import (
	"bytes"
	"context"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"strings"
	"time"
)

const (
	defaultBaseURL = "https://generativelanguage.googleapis.com"
	defaultModel   = "gemini-flash-latest"
	scanPrompt     = `Baca tulisan tangan atau teks pada gambar ini apa adanya tanpa mengarang atau menambahkan isi yang tidak terlihat. Kembalikan hanya JSON dengan format {"title":"...","content":"..."}. Jika catatan tidak memiliki judul eksplisit, buat judul singkat maksimal 100 karakter dari teks yang terbaca. Jika tidak ada teks yang terbaca, kembalikan {"title":"","content":""}.`
)

var (
	ErrRateLimited = errors.New("gemini rate limited")
	ErrTimeout     = errors.New("gemini timeout")
	ErrUpstream    = errors.New("gemini upstream error")
)

type ScanResult struct {
	Title   string `json:"title"`
	Content string `json:"content"`
}

type Client struct {
	APIKey     string
	Model      string
	BaseURL    string
	HTTPClient *http.Client
}

func NewClient(apiKey, model string) *Client {
	if strings.TrimSpace(model) == "" {
		model = defaultModel
	}
	return &Client{
		APIKey:  strings.TrimSpace(apiKey),
		Model:   strings.TrimSpace(model),
		BaseURL: defaultBaseURL,
		HTTPClient: &http.Client{
			Timeout: 55 * time.Second,
		},
	}
}

type generateRequest struct {
	Contents         []content        `json:"contents"`
	GenerationConfig generationConfig `json:"generationConfig"`
}

type content struct {
	Parts []part `json:"parts"`
}

type part struct {
	Text       string      `json:"text,omitempty"`
	InlineData *inlineData `json:"inline_data,omitempty"`
}

type inlineData struct {
	MimeType string `json:"mime_type"`
	Data     string `json:"data"`
}

type generationConfig struct {
	ResponseMimeType string  `json:"responseMimeType"`
	Temperature      float64 `json:"temperature"`
}

type generateResponse struct {
	Candidates []struct {
		Content struct {
			Parts []struct {
				Text string `json:"text"`
			} `json:"parts"`
		} `json:"content"`
	} `json:"candidates"`
}

func (c *Client) Scan(ctx context.Context, imageBytes []byte, mimeType string) (ScanResult, error) {
	if c.APIKey == "" {
		return ScanResult{}, fmt.Errorf("%w: GEMINI_API_KEY kosong", ErrUpstream)
	}

	reqBody := generateRequest{
		Contents: []content{
			{
				Parts: []part{
					{Text: scanPrompt},
					{
						InlineData: &inlineData{
							MimeType: mimeType,
							Data:     base64.StdEncoding.EncodeToString(imageBytes),
						},
					},
				},
			},
		},
		GenerationConfig: generationConfig{
			ResponseMimeType: "application/json",
			Temperature:      0.1,
		},
	}

	payload, err := json.Marshal(reqBody)
	if err != nil {
		return ScanResult{}, fmt.Errorf("%w: %v", ErrUpstream, err)
	}

	baseURL := strings.TrimRight(c.BaseURL, "/")
	if baseURL == "" {
		baseURL = defaultBaseURL
	}
	endpoint := fmt.Sprintf("%s/v1beta/models/%s:generateContent", baseURL, c.Model)

	req, err := http.NewRequestWithContext(ctx, http.MethodPost, endpoint, bytes.NewReader(payload))
	if err != nil {
		return ScanResult{}, fmt.Errorf("%w: %v", ErrUpstream, err)
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("x-goog-api-key", c.APIKey)

	httpClient := c.HTTPClient
	if httpClient == nil {
		httpClient = &http.Client{Timeout: 55 * time.Second}
	}

	resp, err := httpClient.Do(req)
	if err != nil {
		if errors.Is(err, context.DeadlineExceeded) || isTimeoutError(err) {
			return ScanResult{}, fmt.Errorf("%w: %v", ErrTimeout, err)
		}
		return ScanResult{}, fmt.Errorf("%w: %v", ErrUpstream, err)
	}
	defer resp.Body.Close()

	body, err := io.ReadAll(io.LimitReader(resp.Body, 2<<20))
	if err != nil {
		return ScanResult{}, fmt.Errorf("%w: %v", ErrUpstream, err)
	}

	if resp.StatusCode == http.StatusTooManyRequests {
		return ScanResult{}, ErrRateLimited
	}
	if resp.StatusCode == http.StatusGatewayTimeout || resp.StatusCode == http.StatusRequestTimeout {
		return ScanResult{}, ErrTimeout
	}
	if resp.StatusCode < 200 || resp.StatusCode >= 300 {
		return ScanResult{}, fmt.Errorf("%w: status %d", ErrUpstream, resp.StatusCode)
	}

	var parsed generateResponse
	if err := json.Unmarshal(body, &parsed); err != nil {
		return ScanResult{}, fmt.Errorf("%w: %v", ErrUpstream, err)
	}
	if len(parsed.Candidates) == 0 || len(parsed.Candidates[0].Content.Parts) == 0 {
		return ScanResult{}, nil
	}

	rawText := cleanJSONText(parsed.Candidates[0].Content.Parts[0].Text)
	if rawText == "" {
		return ScanResult{}, nil
	}

	var result ScanResult
	if err := json.Unmarshal([]byte(rawText), &result); err != nil {
		return ScanResult{}, fmt.Errorf("%w: %v", ErrUpstream, err)
	}
	result.Title = strings.TrimSpace(result.Title)
	result.Content = strings.TrimSpace(result.Content)
	return result, nil
}

func cleanJSONText(s string) string {
	s = strings.TrimSpace(s)
	if strings.HasPrefix(s, "```") {
		if idx := strings.Index(s, "\n"); idx != -1 {
			s = s[idx+1:]
		}
		s = strings.TrimSuffix(s, "```")
		s = strings.TrimSpace(s)
	}
	return s
}

func isTimeoutError(err error) bool {
	type timeout interface{ Timeout() bool }
	var te timeout
	return errors.As(err, &te) && te.Timeout()
}
