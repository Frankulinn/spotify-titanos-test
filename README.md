# iframe-test — bac à sable Spotify / Titan OS

Trois pages autonomes, sans dépendance, servies par n'importe quel serveur statique.

| Fichier | À quoi ça sert |
|---|---|
| `index.html` | Démontre que `open.spotify.com` refuse l'iframe (CSP `frame-ancestors`), et compare avec un embed officiel qui, lui, s'affiche. |
| `capability-probe.html` | Dit si le **Web Playback SDK** a une chance de lire sur un appareil donné : EME audio-seul, MSE, codecs, `crypto.subtle`, démarrage du SDK. Ne lit aucun son, ne demande aucune connexion. |
| `connect.html` | Prototype de **télécommande Spotify Connect** : PKCE + Web API. Pilote un appareil Spotify existant. Aucun DRM, aucun EME. |
| `sdk-player.html` | L'app complète : **catalogue** (playlists, albums enregistrés, récemment écouté) + **lecture sur la TV** via le Web Playback SDK. Pré-vol EME, `Spotify.Player`, et les quatre écouteurs d'erreur traduits en cause réelle. Scopes distincts de `connect.html`, donc autorisation séparée. |

## Scopes demandés par `sdk-player.html`

`streaming`, `user-read-email`, `user-read-private`, `user-read-playback-state`, `user-modify-playback-state`, `playlist-read-private`, `playlist-read-collaborative`, `user-library-read`, `user-read-recently-played`.

Si vous vous étiez connecté avec une version antérieure de la page, le jeton stocké n'a pas les scopes du catalogue : la page le détecte, l'explique et affiche un bouton **Réautoriser**.

## Parcours dans l'app

L'app ouvre sur le **catalogue**, puisque c'est de là qu'on lance quelque chose. Quatre onglets — Playlists, Titres likés, Albums enregistrés, Récemment écouté — une grille de vignettes à 5 colonnes, navigation aux flèches avec défilement automatique.

**Deux niveaux.** OK sur une playlist ou un album n'envoie pas la lecture : ça ouvre la **liste de ses titres**, une rangée par morceau, avec un bouton *Tout lire* en tête. L'onglet *Titres likés* ouvre directement cette même liste. **Retour** (ou le bouton *◂ Retour*) remonte de la liste à la grille ; depuis la grille, c'est là qu'il faudra brancher le dialogue de sortie que Titan OS impose. Touche **verte** : bascule catalogue / lecteur.

OK sur un morceau enchaîne tout : préparation du lecteur SDK (dans le fil du geste, condition de l'activation audio), puis `PUT /me/player/play` avec `device_id` de la TV, puis bascule sur l'écran lecteur. Si le lecteur local ne démarre pas — EME refusé sur un modèle ancien — la lecture part sur l'appareil Spotify actif plutôt que d'échouer.

Une playlist et un album se lancent par `context_uri` + `offset`, donc la file suit le reste de la sélection. Les **titres likés n'ont pas de contexte** exposé par l'API : la page envoie à la place une file explicite de 100 URI à partir du morceau choisi. Conséquence à connaître : au-delà de 100 titres après celui qu'on lance, la file s'arrête.

## Serveur local

```powershell
python -m http.server 8111 --directory .
```

Puis `http://127.0.0.1:8111/connect.html`.

## Mise en route de `connect.html`

1. Sur le dashboard développeur Spotify, créez une app. Notez le **Client ID** (pas besoin du secret : PKCE est un flux de client public).
2. Dans les **Redirect URIs** de l'app, déclarez l'URI **exactement** telle que `connect.html` l'affiche sur son écran de connexion. Elle vaut `location.origin + location.pathname`, donc :
   - en local : `http://127.0.0.1:8111/connect.html`
   - sur la TV : `https://votre-domaine/chemin/connect.html`
3. Ouvrez la page, collez le Client ID, **Se connecter**.
4. Ouvrez Spotify sur un autre appareil du même compte (téléphone, PC, enceinte) pour qu'il apparaisse dans la liste des appareils, puis transférez-y la lecture.

### Deux contraintes à ne pas découvrir en route

- **HTTPS obligatoire sur la TV.** Depuis février 2025, Spotify refuse les URI de redirection en HTTP, sauf les littéraux de loopback (`http://127.0.0.1`, `http://[::1]`) ; `localhost` est explicitement rejeté. Et PKCE a besoin de `crypto.subtle`, qui n'existe qu'en contexte sécurisé. Les deux contraintes pointent dans la même direction : hébergez l'app en HTTPS.
- **Premium requis.** Les endpoints `/me/player/*` qui *modifient* la lecture renvoient 403 sur un compte gratuit. La lecture de l'état fonctionne, les commandes non.

### Codes d'erreur que la page sait nommer

| Code | Sens |
|---|---|
| 401 | Jeton expiré — un renouvellement est tenté automatiquement. |
| 403 | Premium requis pour cette commande. |
| 404 | Aucun appareil actif : ouvrez Spotify ailleurs, puis transférez. |
| 429 | Quota atteint — la page respecte `Retry-After` et se met en pause. |

## Télécommande

Navigation par flèches sur une grille (`data-row` sur chaque élément focusable), OK pour activer, et les touches média de Titan OS sont câblées : Play/Pause (179, 415, 19), suivant (417), rewind (412), stop (413), volume sur chaîne +/− (33, 34). Les codes viennent de la doc Titan OS ; `Retour` vaut 8 sur Philips et 461 sur JVC.

`connect.html` journalise la touche Retour sans agir : Titan OS **impose** un dialogue de confirmation avant de quitter depuis l'écran principal, à brancher selon votre design.

## Obtenir le son sur la TV (`sdk-player.html`)

Déclarez aussi `…/sdk-player.html` dans les Redirect URIs (l'URI inclut le chemin, donc chaque page a la sienne). La page demande le scope `streaming`, que `connect.html` ne demande pas : il faut réautoriser.

Séquence : **Lire sur cette TV** (OK) → pré-vol EME → chargement du SDK → `activateElement()` → `connect()` → sur `ready`, transfert de la lecture vers la TV.

`activateElement()` doit impérativement être appelé dans le fil d'un geste utilisateur, sinon le navigateur refuse de démarrer le son. C'est pourquoi l'activation est un bouton et non un démarrage automatique.

### Lire le résultat

| Ce que vous voyez | Ce que ça veut dire |
|---|---|
| Pré-vol EME tout rouge | Le moteur n'accorde aucun key system pour un flux **audio seul**. C'est le mur. Vérifiez d'abord HTTPS, puis changez de modèle de TV ou renoncez à la lecture locale. |
| `EMEError` / `No supported keysystems` | Même conclusion, confirmée par le SDK lui-même. |
| `account_error` | Pas Premium, forfait mobile-only, ou scope `streaming` absent. |
| `authentication_error` | Jeton ou URI de redirection incorrects. |
| `connect()` → `false` | Le SDK a renoncé sans message : presque toujours l'EME. |
| Aucun appel de `onSpotifyWebPlaybackSDKReady` après 15 s | Le SDK a abandonné silencieusement au démarrage. |
| `ready` puis `404` au transfert | Tout fonctionne : il n'y avait simplement aucune lecture à transférer. Appuyez sur ▶. |

Le `preview_url` de la Web API n'est pas une alternative : Spotify ne le remplit plus pour les apps enregistrées après le 27 novembre 2024.

Pour passer du PC à la TV, il faut une origine HTTPS : voir [DEPLOY.md](DEPLOY.md).

## Portée des tests

Les gammes Titan OS n'ont pas le même moteur : Chromium 122 sur 2025–2026, Chrome 112 sur 2023–2024, Chrome 84 sur 2022, Chrome 49 sur 2020–2021 (et pas de Widevine sur les NVT671 de 2020–2021). `connect.html` ne demande rien d'exotique et devrait tenir très bas dans la gamme ; `capability-probe.html` est là précisément pour mesurer où le SDK, lui, décroche.

## Pas de lecture en arrière-plan

Vérifié sur la TV : naviguer dans le site conserve la lecture, mais **revenir à l'accueil de Titan OS ferme l'application** — c'est un navigateur, il est tué, le son s'arrête. Aucun contournement côté page : l'app doit rester au premier plan. Concevez donc l'écran lecteur comme un écran qu'on laisse affiché (c'est aussi pour ça qu'il mérite une mise en page lisible de loin), et ne promettez pas de lecture en fond.

Si vous voulez du son pendant que la TV fait autre chose, il faut un autre appareil : lancer la lecture sur le téléphone ou une enceinte, la TV ne servant alors que de télécommande (`connect.html`).
