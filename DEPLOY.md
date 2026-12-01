# Servir les pages en HTTPS pour la TV

Le PC lit le son via `http://127.0.0.1` parce que le loopback est un **contexte sécurisé**. La TV n'a pas ce privilège : en `http://10.0.0.145:8111` l'EME est désactivé d'office et le SDK échouera **pour cette seule raison**, sans rapport avec le CDM de la TV. Ne tirez aucune conclusion d'un test en HTTP sur la TV.

Il faut donc une origine HTTPS dont le certificat est **déjà reconnu** par la TV. Cela exclut l'auto-signé : Titan OS ne vous laisse pas installer d'autorité de certification.

## Pourquoi GitHub Pages

C'est aussi le chemin de production : Titan OS déploie les apps par URL hébergée. Ce que vous montez pour tester devient ce que vous publiez. Certificat valide, URL stable, gratuit, zéro infrastructure à maintenir.

L'URL sera de la forme :

```
https://frankulinn.github.io/spotify-titanos-test/sdk-player.html
```

**L'URL stable est le point important.** Chaque origine doit être déclarée dans les *Redirect URIs* de votre app Spotify, chemin compris — une URL qui change vous ferait rééditer le dashboard à chaque fois.

Les pages s'adaptent seules au sous-chemin `/spotify-titanos-test/` : l'URI de redirection est calculée par `location.origin + location.pathname`, et affichée à l'écran pour que vous n'ayez qu'à la recopier.

## Mise en ligne

```powershell
gh repo create spotify-titanos-test --public --source=. --push
```

```powershell
gh api -X POST repos/Frankulinn/spotify-titanos-test/pages -f "source[branch]=main" -f "source[path]=/"
```

Comptez une à deux minutes avant la première publication. Vérifiez l'état avec :

```powershell
gh api repos/Frankulinn/spotify-titanos-test/pages --jq ".status, .html_url"
```

## Itérer

```powershell
git add . ; git commit -m "ajustement" ; git push
```

Le déploiement prend quelques dizaines de secondes. **Les TV cachent agressivement** : si votre modification ne semble pas prise en compte, c'est le cache de la TV, pas le déploiement. Rechargez, ou ajoutez un paramètre jetable à l'URL (`?v=2`).

## Déclarer les URI dans le dashboard Spotify

Une URI par page, puisque le chemin compte :

```
https://frankulinn.github.io/spotify-titanos-test/sdk-player.html
https://frankulinn.github.io/spotify-titanos-test/connect.html
```

Gardez aussi les URI de loopback pour continuer à tester sur le PC :

```
http://127.0.0.1:8111/sdk-player.html
http://127.0.0.1:8111/connect.html
```

## Dépôt public ou privé

Ces pages ne contiennent **aucun secret** : le Client ID est saisi à l'exécution et reste dans le `localStorage` de la TV, et PKCE ne nécessite pas de client secret. Un dépôt public n'expose donc rien de sensible.

GitHub Pages sur dépôt **privé** exige un plan payant. Si vous voulez du privé sans payer, Cloudflare Pages et Netlify servent gratuitement depuis un dépôt privé.

## Vérifications une fois sur la TV

Sur `https://…/sdk-player.html`, dans cet ordre :

1. **`isSecureContext: true`** en haut du journal. Si c'est `false`, rien d'autre ne compte.
2. **Pré-vol EME** : au moins une ligne verte `ACCORDÉ`.
3. **`READY — device_id …`**, puis du son.

Puis les deux inconnues que la documentation Titan OS ne couvre pas :

- **L'audio survit-il à l'arrière-plan ?** Lancez la lecture, changez de source, revenez.
- **Le clavier à l'écran** pour la première saisie, avec le bug connu où `Enter` dans un `<input>` ouvre deux claviers. Une fois le refresh token en place, la question ne se repose plus.

---

## Annexe — la piste Docker + Caddy, et pourquoi elle a été écartée

Les fichiers `Dockerfile`, `docker-compose.yml` et `caddy/` restent dans le dépôt à titre de référence. Ils fonctionnent, mais ils demandent tous **un nom de domaine**, et c'est incontournable :

Depuis 2016, aucune autorité de certification publique n'émet de certificat pour une IP privée ou pour un nom que vous ne possédez pas. « Du HTTPS purement local qu'une TV accepte » n'existe donc pas. Let's Encrypt ne change rien à cela — c'est déjà Let's Encrypt qui délivre le certificat dans ces configurations ; le DNS-01 n'est qu'une façon de lui prouver que le nom est à vous.

Les trois modes prévus :

| Mode | Certificat | Prérequis |
|---|---|---|
| `Caddyfile.dns01` | Let's Encrypt valide | domaine sur Cloudflare + jeton API ; rien d'exposé sur l'internet |
| `Caddyfile.http01` | Let's Encrypt valide | domaine + port 80 ouvert sur l'internet pendant la validation |
| `Caddyfile.internal` | autorité locale de Caddy | **inutilisable sur la TV** : certificat refusé, donc pas de contexte sécurisé, donc pas d'EME |

La voie gratuite qui évitait l'achat d'un domaine passait par un sous-domaine DuckDNS et le DNS-01 — valable techniquement, mais cela ajoutait un service tiers, un jeton à gérer et un piège de plus (la protection anti-DNS-rebinding de certains routeurs refuse une réponse DNS publique pointant vers une IP privée, et la TV ne résout alors plus le nom).

Pour un projet où l'hébergement final est de toute façon une URL publique, GitHub Pages fait le même travail sans aucune de ces contraintes.
