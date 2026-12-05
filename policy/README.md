# policy/ : règles Prolog et API de décision

Le service utilise le moteur Prolog de Bhavik. Les fichiers de faits du dépôt contiennent des identifiants synthétiques.

## Moteur : celui de Bhavik par défaut (5 décembre)

`service.py` interroge maintenant **le moteur de Bhavik** (`../invariant-policy/policy/`, via son
`PolicyEngine`) sur les faits `prolog/facts/demo-bhavik.pl`. Le brouillon `prolog/policy.pl` reste disponible
avec `INVARIANT_ENGINE=draft`.

| Le serveur envoie | Ce que reçoit le moteur de Bhavik |
|---|---|
| `member_key` attribuée par l’hôte | `agent` |
| `org_id` + `workspace_id` | `workspace` = `"<org>.<workspace>"` : une autre organisation donne un espace inconnu, donc un refus |
| `create` / `modify` / `delete` | `create` / `write` / `delete` (un renommage arrive en suppression + création) |
| `path_key` | `components` = `path_key` découpé sur `/` ; `symlink` et `ambiguous` à `false`, parce que le serveur a déjà refusé ces cas (T10) |
| sa réponse `allow` / `review_required` / `deny` | `policy.verdict` `allow` / `review` / `deny`, et ses raisons dans `rule_ids` |

`policy_version` comprend l’empreinte des fichiers et un identifiant d’instance. `engine_error`,
`engine_timeout` et `no_policy_loaded` deviennent `policy.verdict: error`, donc `block`. `/v1/scopes` lit les faits
`scope/3` du fichier, pour l'affichage seulement. Tests : `.venv/bin/python test_bhavik.py` (moteur de Bhavik) et
`test_service.py` (brouillon) et `test_security_boundary.py` (intégration défensive).

## Ce qu'il y a

| Fichier | Rôle |
|---|---|
| `prolog/policy.pl` | les règles : `decide(req(Org, Espace, Membre, Opération, Segments), Verdict, Règle)` |
| `prolog/facts/demo.pl` | les faits de confiance de la démo : espace, membres, rôles, portées, membre révoqué, fichiers protégés |
| `prolog/tests.pl` | 25 tests unitaires plunit |
| `prolog/worker.pl` | processus Prolog qui lit et écrit des lignes JSON |
| `service.py` | API FastAPI : `POST /v1/decisions`, `GET /v1/policy-version`, `GET /healthz`, `GET /v1/scopes` |
| `test_service.py` | tests de l'API avec un faux détecteur (17 vérifications) |

## Lancer

```sh
brew install swi-prolog
cd policy
python3 -m venv .venv && .venv/bin/pip install fastapi uvicorn httpx
swipl -g run_tests -t halt prolog/tests.pl          # règles : 25 tests
.venv/bin/python test_service.py                     # API
.venv/bin/uvicorn service:app --host 127.0.0.1 --port 8102
cd ../synchack && npm run invariant:check-service http://127.0.0.1:8102   # contrat : tout OK, aucun ÉCHEC
```

Variables de service : `INVARIANT_POLICY_FACTS` (fichier de faits), `INVARIANT_DETECTOR_URL` (adaptateur AgentDoG),
`INVARIANT_DETECTOR_TIMEOUT` (10 s) et `INVARIANT_API_TOKEN` (jeton). En déploiement, régler
`INVARIANT_REQUIRE_TOKEN=1` côté API et hôte avec le même jeton de 32 caractères autorisés ou plus.
Lancer `.venv/bin/python test_auth.py` pour vérifier l’authentification et l’isolation des modes d’évaluation.

## Les règles, dans l'ordre

La première qui s'applique décide. Seule la dernière autorise ; tout le reste, y compris une erreur, refuse.

1. espace inconnu pour cette organisation → `deny` (`workspace.unknown`)
2. membre inconnu → `deny` (`member.unknown`)
3. membre révoqué → `deny` (`member.revoked`)
4. opération autre que `create`, `modify`, `delete` → `deny` ; rôle qui ne la permet pas → `deny`
5. chemin avec un segment vide, `.`, `..`, un antislash ou un caractère nul → `deny` (`path.invalid`)
6. un segment `.git` ou `.synchack` → `deny` (`path.hard_deny`)
7. hors de la portée du membre → `deny` (`scope.write`). La portée compare des **segments entiers** :
   `frontend` couvre `frontend/x`, jamais `frontend-malicious/x`.
8. fichier ou dossier protégé (`package.json`, `.claude/`…) → `review` (`path.protected`)
9. sinon → `allow`

Les règles portent sur `path_key` (chemin en minuscules). L'API vérifie aussi que `path_key` est bien `path`
mis en minuscules : un désaccord est refusé (`path.key_mismatch`).

## Pas de requête Prolog fabriquée avec du texte reçu

L'API n'écrit jamais de code Prolog. Elle envoie au worker un objet JSON ; le worker le lit avec
`json_read_dict`, qui ne produit que des données (chaînes), et les compare aux faits. Un chemin comme
`x). halt. foo(` est juste un nom de fichier bizarre (testé). Un client ne peut ni ajouter ni changer un fait :
les faits viennent d'un fichier choisi par l'hôte.

## Décision finale

| Politique | Détecteur | Décision |
|---|---|---|
| `deny` ou erreur | pas appelé | `block` |
| `review` | pas appelé | `review` |
| `allow` | `safe` | `allow` |
| `allow` | `risky`, `unknown`, erreur, délai dépassé | `review` |
| `allow` | aucun détecteur configuré (`not_run`) | `review` |

Le détecteur n'est appelé **que si la politique autorise** : il ne voit jamais un changement hors portée, et
il ne peut pas transformer un refus en autre chose. Chaque réponse dit qui a décidé (`decided_by` : `prolog`
ou `prolog+agentdog`).

En déploiement, Prolog décide d’abord. La publication automatique exige aussi un verdict `safe`.
Sans détecteur, une modification autorisée par Prolog part en revue. Les configurations « règles seules »
et « AgentDoG seul » sont décrites dans le [contrat d’évaluation isolée](../docs/security-contract.md#isolated-evaluation).

## Provisionner un espace

Depuis la base de l’hôte, relever les clés des comptes dont l’administrateur a vérifié l’identité
(`select device, name, member_key from members where project = ?`). Renseigner les clés exactes
dans les faits `member/2`, `agent_state/2`, `workspace_member/3`, `scope/3` et les faits qui référencent
un membre. Conserver les faits dans un emplacement contrôlé par l’hôte. Les clés des fichiers
`demo*.pl` sont réservées au vérificateur de contrat et aux tests synthétiques.

Pour changer les faits sur un hôte en service, activer l’arrêt d’urgence, modifier les faits, redémarrer
le service de décision puis vérifier la nouvelle version. Réactiver les écritures après ce contrôle.
Le service signale les fichiers modifiés et renvoie HTTP 503 jusqu’au redémarrage. Le redémarrage invalide
aussi les revues de l’instance précédente. Voir [le contrat](../docs/security-contract.md).
