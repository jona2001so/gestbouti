package services

import (
	"bytes"
	"crypto/tls"
	_ "embed"
	"fmt"
	"html/template"
	"log"
	"net"
	"net/smtp"
	"os"
	"strings"
)

//go:embed logo_b64.txt
var logoBase64 string

var (
	smtpHost     = "smtp-relay.brevo.com"
	smtpPort     = "587"
	smtpLogin    = "c112a3001@smtp-brevo.com"
	smtpPassword = "" // défini par la variable d'environnement SMTP_PASSWORD
	senderEmail  = "gestboutique01@gmail.com"
)

func init() {
	if v := os.Getenv("SMTP_PASSWORD"); v != "" {
		smtpPassword = v
	}
	if v := os.Getenv("SMTP_LOGIN"); v != "" {
		smtpLogin = v
	}
	if v := os.Getenv("SMTP_SENDER"); v != "" {
		senderEmail = v
	}
}

const verificationEmailHTML = `<!DOCTYPE html>
<html>
<head><meta charset="utf-8"></head>
<body style="margin:0;padding:0;background:#f4f4f7;font-family:Arial,sans-serif;">
<div style="max-width:480px;margin:40px auto;background:#fff;border-radius:8px;overflow:hidden;box-shadow:0 2px 8px rgba(0,0,0,0.1);">
  <div style="background:#4f46e5;padding:24px;text-align:center;">
    <img src="data:image/png;base64,{{.LogoBase64}}" alt="Gest-Boutique" width="80" height="80" style="border-radius:16px;margin-bottom:12px;" />
    <h1 style="color:#fff;margin:0;font-size:20px;">Gest-Boutique</h1>
  </div>
  <div style="padding:32px 24px;text-align:center;">
    <h2 style="color:#333;margin:0 0 8px;">Vérification de votre email</h2>
    <p style="color:#666;margin:0 0 24px;">Utilisez le code ci-dessous pour valider votre compte.</p>
    <div style="background:#f0f0ff;border-radius:8px;padding:16px;margin:0 0 24px;">
      <span style="font-size:32px;font-weight:bold;letter-spacing:8px;color:#4f46e5;">{{.Code}}</span>
    </div>
    <p style="color:#999;margin:0 0 8px;font-size:13px;">Ce code expire dans {{.Minutes}} minutes.</p>
    <p style="color:#999;margin:0;font-size:13px;">Si vous n'avez pas demandé cet email, ignorez-le.</p>
  </div>
  <div style="background:#f9f9f9;padding:16px;text-align:center;">
    <p style="color:#aaa;margin:0;font-size:12px;">Gest-Boutique — Gestion de boutique intelligente</p>
  </div>
</div>
</body>
</html>`

const resetPasswordEmailHTML = `<!DOCTYPE html>
<html>
<head><meta charset="utf-8"></head>
<body style="margin:0;padding:0;background:#f4f4f7;font-family:Arial,sans-serif;">
<div style="max-width:480px;margin:40px auto;background:#fff;border-radius:8px;overflow:hidden;box-shadow:0 2px 8px rgba(0,0,0,0.1);">
  <div style="background:#4f46e5;padding:24px;text-align:center;">
    <img src="data:image/png;base64,{{.LogoBase64}}" alt="Gest-Boutique" width="80" height="80" style="border-radius:16px;margin-bottom:12px;" />
    <h1 style="color:#fff;margin:0;font-size:20px;">Gest-Boutique</h1>
  </div>
  <div style="padding:32px 24px;text-align:center;">
    <h2 style="color:#333;margin:0 0 8px;">Réinitialisation du mot de passe</h2>
    <p style="color:#666;margin:0 0 24px;">Vous avez demandé la réinitialisation de votre mot de passe. Cliquez sur le bouton ci-dessous pour en créer un nouveau.</p>
    <a href="{{.ResetURL}}" style="display:inline-block;background:#4f46e5;color:#fff;text-decoration:none;padding:14px 32px;border-radius:8px;font-size:16px;font-weight:bold;">Réinitialiser mon mot de passe</a>
    <p style="color:#999;margin:24px 0 8px;font-size:13px;">Ce lien expire dans 1 heure.</p>
    <p style="color:#999;margin:0;font-size:13px;">Si vous n'avez pas demandé cet email, ignorez-le.</p>
  </div>
  <div style="background:#f9f9f9;padding:16px;text-align:center;">
    <p style="color:#aaa;margin:0;font-size:12px;">Gest-Boutique — Gestion de boutique intelligente</p>
  </div>
</div>
</body>
</html>`

type emailData struct {
	LogoBase64 string
}

type verificationEmailData struct {
	Code       string
	Minutes    int
	LogoBase64 string
}

type resetPasswordEmailData struct {
	ResetURL   string
	LogoBase64 string
}

func sendHTML(toEmail, subject, html string) error {
	mime := "MIME-version: 1.0;\nContent-Type: text/html; charset=\"UTF-8\";\n\n"
	rawMsg := fmt.Sprintf("From: %s\r\nTo: %s\r\nSubject: %s\r\n%s\r\n%s",
		senderEmail, toEmail, subject, mime, html)

	addr := fmt.Sprintf("%s:%s", smtpHost, smtpPort)
	auth := smtp.PlainAuth("", smtpLogin, smtpPassword, smtpHost)

	conn, err := net.Dial("tcp", addr)
	if err != nil {
		return fmt.Errorf("dial: %w", err)
	}
	defer conn.Close()

	client, err := smtp.NewClient(conn, smtpHost)
	if err != nil {
		return fmt.Errorf("smtp client: %w", err)
	}
	defer client.Close()

	if err = client.StartTLS(&tls.Config{
		ServerName:         smtpHost,
		InsecureSkipVerify: true,
	}); err != nil {
		return fmt.Errorf("starttls: %w", err)
	}

	if err = client.Auth(auth); err != nil {
		return fmt.Errorf("smtp auth: %w", err)
	}
	if err = client.Mail(senderEmail); err != nil {
		return fmt.Errorf("smtp mail: %w", err)
	}
	if err = client.Rcpt(toEmail); err != nil {
		return fmt.Errorf("smtp rcpt: %w", err)
	}

	w, err := client.Data()
	if err != nil {
		return fmt.Errorf("smtp data: %w", err)
	}
	if _, err = w.Write([]byte(rawMsg)); err != nil {
		return fmt.Errorf("smtp write: %w", err)
	}
	if err = w.Close(); err != nil {
		return fmt.Errorf("smtp close: %w", err)
	}

	return client.Quit()
}

func renderTemplate(htmlContent string, data interface{}) (string, error) {
	tmpl, err := template.New("email").Parse(htmlContent)
	if err != nil {
		return "", err
	}
	var buf bytes.Buffer
	if err = tmpl.Execute(&buf, data); err != nil {
		return "", err
	}
	return buf.String(), nil
}

func SendVerificationEmail(toEmail, code string) error {
	html, err := renderTemplate(verificationEmailHTML, verificationEmailData{
		Code:       code,
		Minutes:    30,
		LogoBase64: strings.TrimSpace(logoBase64),
	})
	if err != nil {
		return err
	}
	if err := sendHTML(toEmail, "Votre code de vérification Gest-Boutique", html); err != nil {
		return err
	}
	log.Printf("[BREVO] Email de vérification envoyé à %s", toEmail)
	return nil
}

func SendResetPasswordEmail(toEmail, resetURL string) error {
	html, err := renderTemplate(resetPasswordEmailHTML, resetPasswordEmailData{
		ResetURL:   resetURL,
		LogoBase64: strings.TrimSpace(logoBase64),
	})
	if err != nil {
		return err
	}
	if err := sendHTML(toEmail, "Réinitialisation de votre mot de passe Gest-Boutique", html); err != nil {
		return err
	}
	log.Printf("[BREVO] Email de réinitialisation envoyé à %s", toEmail)
	return nil
}
