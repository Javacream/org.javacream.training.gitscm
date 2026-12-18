# GitLab-Server für das Git-Training

Docker-basierte GitLab-CE-Instanz mit automatischer Einrichtung von 21 Trainingsbenutzern und 22 Repositories.

- Weboberfläche und Git über HTTP: http://javacream.eu:9080
- Git über SSH: Port 2222
- Persistente Daten: `config/`, `data/`, `logs/`
- Eigenes Docker-Image: `javacream/gitlab-training:1.0`

Die HTTP-Variante ist für ein abgeschottetes Trainingsnetz vorgesehen, nicht für den ungeschützten Betrieb im Internet.

## Voraussetzungen

- Docker Engine
- Docker Compose ab Version 2.30 (für `post_start`)
- DNS-Auflösung von `javacream.eu` auf den Server
- Freie Ports 9080 und 2222

## Server starten

Repository auf dem Server auschecken:

```bash
git clone --branch training https://github.com/Javacream/org.javacream.training.gitscm.git
cd org.javacream.training.gitscm/server/gitlab/docker
```

Konfiguration anlegen:

```bash
cp .env.example .env
chmod 600 .env
nano .env
```

In der Datei `.env` die folgenden Variablen setzen:

| Variable | Bedeutung |
| --- | --- |
| `GITLAB_ROOT_PASSWORD` | Initialpasswort des Administrators `root` |
| `TRAINING_PASSWORD_PREFIX` | Gemeinsamer Passwortstamm der Trainingsbenutzer; das Skript ergänzt für javacream die 0 und für user1 bis user20 die jeweilige Nummer |
| `GITLAB_VERSION` | GitLab-CE-Image-Tag; standardmäßig `latest` |

Ausreichend lange, von GitLab akzeptierte Passwörter verwenden. Die Datei `.env` nicht committen. Bei der Übernahme einer bestehenden Installation die exakt installierte GitLab-CE-Version angeben, die bisherigen Datenverzeichnisse verwenden und vorhandene Passwörter beibehalten.

Image bauen und GitLab starten:

```bash
docker compose up -d --build
```

Das Skript `scripts/init.sh` wartet auf die Betriebsbereitschaft von GitLab und ruft anschließend `scripts/create-users.rb` auf. Die Initialisierung legt fehlende Benutzer, Gruppen und Repositories an; vorhandene Benutzer und Repositories werden nicht zurückgesetzt.

Status und Betriebsbereitschaft prüfen:

```bash
docker compose ps
docker compose logs -f gitlab
docker compose exec gitlab gitlab-ctl status
docker compose exec gitlab curl -fsS 'http://127.0.0.1:9080/-/readiness?all=1'
```

Die Erstinitialisierung kann mehrere Minuten dauern. Nach erfolgreicher Einrichtung ist die Anmeldung über http://javacream.eu:9080 möglich.

Falls nötig, lässt sich die Initialisierung erneut ausführen:

```bash
docker compose exec gitlab /opt/training/init.sh
```

## Trainingsumgebung

| Benutzer bzw. Gruppe | Repository | Berechtigung |
| --- | --- | --- |
| javacream | `javacream/javacream` | Persönliches Repository |
| user1 bis user20 | `user1/user1` bis `user20/user20` | Jeweils persönliches Repository |
| users (URL-Pfad: training-users) | `training-users/training` | javacream: Owner; Teilnehmende: Developer (Pull und Push) |

Alle Repositories sind privat und werden mit einer initialen `README.md` angelegt.

Beispiel für den Zugriff über HTTP:

```bash
git clone http://javacream.eu:9080/javacream/javacream.git
git clone http://javacream.eu:9080/training-users/training.git
```

## Repositories zurücksetzen (Reset)

Nach einem Training können alle 22 Trainings-Repositories gelöscht und mit jeweils einer initialen `README.md` sowie einem Initial-Commit neu erstellt werden. Andere Projekte bleiben unberührt. Benutzer, Passwörter und Gruppenmitgliedschaften bleiben bestehen. Die Gruppe erhält Developer-Push- und Merge-Rechte auf dem Default-Branch; Force Push bleibt deaktiviert. Die Regeln gelten für neu angelegte Projekte in der Trainingsgruppe.

Bei laufendem GitLab aus dem Docker-Verzeichnis ausführen:

```bash
# Vorschau: keine Änderung
./reset.sh --dry-run

# Reset mit Sicherheitsabfrage
./reset.sh

# Reset ohne Sicherheitsabfrage (Automatisierung)
./reset.sh --yes
```

Beim interaktiven Reset muss nach der Vorschau `RESET` eingegeben werden.

**Achtung:** Commit-Historien, Branches, Issues, Merge Requests und projektspezifische Einstellungen werden unwiderruflich gelöscht. Bei Bedarf vorher sichern. Während des Resets keine Pushes oder parallele Initialisierung durchführen. Bei Fehlern kann der Reset teilweise ausgeführt sein; es gibt keinen automatischen Rollback. Das Skript verwendet GitLab-interne Ruby-APIs und ist auf der eingesetzten GitLab-Version zu testen.

Das Reset-Skript funktioniert auch mit einer bestehenden Installation, sofern der Container `gitlab` heißt und die Trainingsbenutzer und die Gruppe vorhanden sind.

## Server stoppen und erneut starten

```bash
docker compose down
docker compose up -d
```

Die Daten in den lokalen Verzeichnissen `config/`, `data/` und `logs/` bleiben erhalten. Das Stoppen des Servers setzt die Repositories nicht zurück.
