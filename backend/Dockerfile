# ---- Étape de build ----
FROM golang:1.24-alpine AS builder
WORKDIR /app

COPY go.mod go.sum ./
RUN go mod download

COPY . .
RUN CGO_ENABLED=0 GOOS=linux go build -o gestboutique-backend .

# ---- Étape runtime ----
FROM alpine:3.20
WORKDIR /app

RUN apk add --no-cache ca-certificates

COPY --from=builder /app/gestboutique-backend ./
COPY --from=builder /app/web-app ./web-app
COPY --from=builder /app/web-admin ./web-admin
COPY --from=builder /app/downloads ./downloads

ENV PORT=8080
EXPOSE 8080

CMD ["./gestboutique-backend"]