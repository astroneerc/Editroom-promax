package main

import (
	"crypto/rand"
	_ "embed"
	"net"
	"net/http"
	"time"
)

//go:embed studio.html
var page []byte

// Serve exactly one embedded, read-only page on an ephemeral loopback port.
// Chromium treats loopback as a trusted context for WebCodecs. The server has
// no filesystem routes, project APIs, external assets or upload endpoints.
func localPage() (string, *http.Server, error) {
	sock, err := net.Listen("tcp4", "127.0.0.1:0")
	if err != nil {
		return "", nil, err
	}
	host := sock.Addr().String()
	path := "/" + rand.Text() + "/studio.html"
	server := &http.Server{ReadHeaderTimeout: 5 * time.Second, IdleTimeout: 30 * time.Second, MaxHeaderBytes: 16384,
		Handler: http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			if r.Host != host || r.URL.Path != path || r.Method != "GET" {
				http.NotFound(w, r)
				return
			}
			w.Header().Set("Content-Type", "text/html; charset=utf-8")
			w.Header().Set("Cache-Control", "no-store")
			w.Header().Set("X-Content-Type-Options", "nosniff")
			w.Header().Set("X-Frame-Options", "DENY")
			w.Header().Set("Referrer-Policy", "no-referrer")
			w.Write(page)
		})}
	go server.Serve(sock)
	return "http://" + host + path, server, nil
}
