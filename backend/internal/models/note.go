package models

import "time"

type Note struct {
	ID     int64 `json:"id" `
	UserID int64 `json:"-"`

	Title      string    `json:"title"`
	Content    string    `json:"content" `
	CreateTime time.Time `json:"created_at" `
}
