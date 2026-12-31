package main

import (
	"bytes"
	"io"
	"net/http"
	"testing"
	"time"
)

func TestLocalPage(t *testing.T) {
	address, s, err := localPage()
	if err != nil {
		t.Fatal(err)
	}
	defer s.Close()
	c := http.Client{Timeout: 5 * time.Second}
	for _, test := range []struct {
		verb, url, host string
		status          int
	}{
		{"GET", address, "", 200}, {"GET", address + "x", "", 404}, {"POST", address, "", 404}, {"GET", address, "example.invalid", 404},
	} {
		r, err := http.NewRequest(test.verb, test.url, nil)
		if err != nil {
			t.Fatal(err)
		}
		if test.host != "" {
			r.Host = test.host
		}
		resp, err := c.Do(r)
		if err != nil {
			t.Fatal(err)
		}
		data, err := io.ReadAll(resp.Body)
		resp.Body.Close()
		if err != nil || resp.StatusCode != test.status {
			t.Fatalf("unexpected response %v, %v", resp.StatusCode, err)
		}
		if test.status == 200 && (!bytes.Equal(data, page) || resp.Header.Get("X-Frame-Options") != "DENY") {
			t.Fatal("page mismatch")
		}
	}
	if err = s.Close(); err != nil {
		t.Fatal(err)
	}
	if resp, err := c.Get(address); err == nil {
		resp.Body.Close()
		t.Fatal("server still active after close")
	}
}
