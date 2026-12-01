# Caddy enrichi du module DNS Cloudflare.
#
# Pourquoi reconstruire : l'image officielle ne contient aucun fournisseur DNS.
# Or le challenge DNS-01 est le seul qui permette d'obtenir un certificat
# Let's Encrypt VALIDE pour une machine qui n'est pas joignable depuis
# l'internet — exactement notre cas sur un réseau domestique.
FROM caddy:2-builder AS builder
RUN xcaddy build --with github.com/caddy-dns/cloudflare

FROM caddy:2
COPY --from=builder /usr/bin/caddy /usr/bin/caddy
