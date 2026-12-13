#!/usr/bin/env bash
# Crée, ou recrée, l'instance Cloud SQL du module et sa base « bibliotheque ».
#
# À lancer dans Cloud Shell, une fois le projet choisi (gcloud config set project <identifiant>) :
#     bash create_instance.sh
#
# Le script peut être relancé sans risque : il ne crée que ce qui manque. Il affiche à la fin les
# cinq lignes à coller dans le fichier .env du dépôt.
set -euo pipefail

INSTANCE="bibliotheque"                       # nom de l'instance, le serveur
DATABASE="bibliotheque"                       # nom de la base créée dans l'instance
REGION="europe-west1"                         # Belgique
PASSWORD_FILE="$HOME/.bibliotheque_password"  # mot de passe gardé dans votre dossier Cloud Shell

PROJECT="$(gcloud config get-value project 2>/dev/null)"
if [ -z "$PROJECT" ] || [ "$PROJECT" = "(unset)" ]; then
  echo "❌ Aucun projet choisi. Lancez d'abord : gcloud config set project <identifiant de votre projet>"
  exit 1
fi
echo "Projet : $PROJECT"

# Le mot de passe de l'utilisateur postgres est tiré au hasard la première fois, puis relu :
# une instance recréée garde ainsi le même mot de passe.
if [ ! -s "$PASSWORD_FILE" ]; then
  (umask 077 && openssl rand -base64 24 | tr -d '/+=' > "$PASSWORD_FILE")
fi
PASSWORD="$(cat "$PASSWORD_FILE")"

if gcloud sql instances describe "$INSTANCE" >/dev/null 2>&1; then
  echo "L'instance $INSTANCE existe déjà : elle n'est pas recréée."
  gcloud sql users set-password postgres --instance="$INSTANCE" --password="$PASSWORD" --quiet
else
  echo "Création de l'instance $INSTANCE : comptez 10 à 15 minutes, sans fermer cette fenêtre."
  gcloud sql instances create "$INSTANCE" \
    --database-version=POSTGRES_16 \
    --edition=enterprise \
    --tier=db-f1-micro \
    --region="$REGION" \
    --availability-type=ZONAL \
    --storage-type=HDD \
    --storage-size=10GB \
    --no-storage-auto-increase \
    --no-backup \
    --assign-ip \
    --authorized-networks=0.0.0.0/0 \
    --ssl-mode=ENCRYPTED_ONLY \
    --root-password="$PASSWORD"
fi

if gcloud sql databases describe "$DATABASE" --instance="$INSTANCE" >/dev/null 2>&1; then
  echo "La base $DATABASE existe déjà."
else
  gcloud sql databases create "$DATABASE" --instance="$INSTANCE"
fi

HOST="$(gcloud sql instances describe "$INSTANCE" --format='value(ipAddresses[0].ipAddress)')"

echo
echo "✅ Instance prête. Collez ces cinq lignes dans le fichier .env du dépôt :"
echo
echo "POSTGRES_HOST=$HOST"
echo "POSTGRES_PORT=5432"
echo "POSTGRES_DB=$DATABASE"
echo "POSTGRES_USER=postgres"
echo "POSTGRES_PASSWORD=$PASSWORD"
echo
echo "⚠️ Cette instance est facturée tant qu'elle existe. Pour la supprimer :"
echo "    gcloud sql instances delete $INSTANCE"
