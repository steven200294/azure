#!/bin/bash
# ============================================================
# Script de provisioning automatique de la VM
# Exécuté au premier démarrage via cloud-init (custom_data)
# ============================================================

set -e
exec > /var/log/setup.log 2>&1
echo "=== Début du provisioning : $(date) ==="

# Variables injectées par Terraform
STORAGE_ACCOUNT_NAME="${storage_account_name}"
STORAGE_ACCOUNT_KEY="${storage_account_key}"
CONTAINER_NAME="${container_name}"
DB_NAME="${db_name}"
DB_USER="${db_user}"
DB_PASSWORD="${db_password}"

# ============================================================
# 1. Mise à jour du système
# ============================================================
echo ">>> Mise à jour du système..."
apt-get update -y
apt-get upgrade -y

# ============================================================
# 2. Installation de PostgreSQL (local sur la VM)
# ============================================================
echo ">>> Installation de PostgreSQL..."
apt-get install -y postgresql postgresql-contrib

# Démarrer PostgreSQL
systemctl start postgresql
systemctl enable postgresql

# Créer l'utilisateur et la base de données
sudo -u postgres psql -c "CREATE USER $DB_USER WITH PASSWORD '$DB_PASSWORD';"
sudo -u postgres psql -c "CREATE DATABASE $DB_NAME OWNER $DB_USER;"
sudo -u postgres psql -c "GRANT ALL PRIVILEGES ON DATABASE $DB_NAME TO $DB_USER;"

# ============================================================
# 3. Installation de Python, pip et dépendances
# ============================================================
echo ">>> Installation de Python et dépendances..."
apt-get install -y python3 python3-pip python3-venv git curl

# ============================================================
# 4. Création du répertoire de l'application
# ============================================================
APP_DIR="/opt/flaskapp"
mkdir -p $APP_DIR
cd $APP_DIR

# ============================================================
# 5. Création de l'environnement virtuel Python
# ============================================================
echo ">>> Création de l'environnement virtuel..."
python3 -m venv venv
source venv/bin/activate

# ============================================================
# 6. Installation des dépendances Python
# ============================================================
echo ">>> Installation des packages Python..."
pip install --upgrade pip
pip install flask flask-sqlalchemy psycopg2-binary azure-storage-blob python-dotenv gunicorn

# ============================================================
# 7. Création du fichier de configuration .env
# ============================================================
echo ">>> Création du fichier .env..."
cat > $APP_DIR/.env << EOF
AZURE_STORAGE_ACCOUNT_NAME=$STORAGE_ACCOUNT_NAME
AZURE_STORAGE_ACCOUNT_KEY=$STORAGE_ACCOUNT_KEY
AZURE_STORAGE_CONTAINER=$CONTAINER_NAME
DATABASE_URL=postgresql://$DB_USER:$DB_PASSWORD@localhost/$DB_NAME
FLASK_ENV=production
SECRET_KEY=$(openssl rand -hex 32)
EOF

# ============================================================
# 8. Copie du code de l'application
# ============================================================
cat > $APP_DIR/app.py << 'PYEOF'
from flask import Flask, request, jsonify
from azure.storage.blob import BlobServiceClient
from dotenv import load_dotenv
import os

load_dotenv()

app = Flask(__name__)

# Configuration Azure Blob Storage
STORAGE_ACCOUNT_NAME = os.getenv("AZURE_STORAGE_ACCOUNT_NAME")
STORAGE_ACCOUNT_KEY  = os.getenv("AZURE_STORAGE_ACCOUNT_KEY")
CONTAINER_NAME       = os.getenv("AZURE_STORAGE_CONTAINER", "static-files")

def get_blob_client():
    connection_string = (
        f"DefaultEndpointsProtocol=https;"
        f"AccountName={STORAGE_ACCOUNT_NAME};"
        f"AccountKey={STORAGE_ACCOUNT_KEY};"
        f"EndpointSuffix=core.windows.net"
    )
    return BlobServiceClient.from_connection_string(connection_string)

@app.route("/")
def index():
    return jsonify({"message": "Flask API opérationnelle !", "status": "ok"})

@app.route("/health")
def health():
    return jsonify({"status": "healthy"})

@app.route("/files", methods=["GET"])
def list_files():
    try:
        client = get_blob_client()
        container = client.get_container_client(CONTAINER_NAME)
        files = [blob.name for blob in container.list_blobs()]
        return jsonify({"files": files, "count": len(files)})
    except Exception as e:
        return jsonify({"error": str(e)}), 500

@app.route("/files/upload", methods=["POST"])
def upload_file():
    if "file" not in request.files:
        return jsonify({"error": "Aucun fichier fourni"}), 400
    file = request.files["file"]
    if file.filename == "":
        return jsonify({"error": "Nom de fichier vide"}), 400
    try:
        client = get_blob_client()
        blob_client = client.get_blob_client(container=CONTAINER_NAME, blob=file.filename)
        blob_client.upload_blob(file, overwrite=True)
        return jsonify({"message": f"Fichier '{file.filename}' uploadé avec succès"}), 201
    except Exception as e:
        return jsonify({"error": str(e)}), 500

@app.route("/files/<filename>", methods=["GET"])
def download_file(filename):
    try:
        client = get_blob_client()
        blob_client = client.get_blob_client(container=CONTAINER_NAME, blob=filename)
        data = blob_client.download_blob().readall()
        return data, 200, {"Content-Disposition": f"attachment; filename={filename}"}
    except Exception as e:
        return jsonify({"error": str(e)}), 404

@app.route("/files/<filename>", methods=["DELETE"])
def delete_file(filename):
    try:
        client = get_blob_client()
        blob_client = client.get_blob_client(container=CONTAINER_NAME, blob=filename)
        blob_client.delete_blob()
        return jsonify({"message": f"Fichier '{filename}' supprimé"})
    except Exception as e:
        return jsonify({"error": str(e)}), 404

if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000, debug=False)
PYEOF

# ============================================================
# 9. Création du service systemd pour démarrage automatique
# ============================================================
echo ">>> Création du service systemd..."
cat > /etc/systemd/system/flaskapp.service << EOF
[Unit]
Description=Flask Application
After=network.target postgresql.service

[Service]
User=root
WorkingDirectory=$APP_DIR
Environment="PATH=$APP_DIR/venv/bin"
EnvironmentFile=$APP_DIR/.env
ExecStart=$APP_DIR/venv/bin/gunicorn --workers 2 --bind 0.0.0.0:5000 app:app
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

# ============================================================
# 10. Activation et démarrage du service
# ============================================================
echo ">>> Activation du service flaskapp..."
systemctl daemon-reload
systemctl enable flaskapp
systemctl start flaskapp

echo "=== Provisioning terminé : $(date) ==="
echo "=== Application disponible sur le port 5000 ==="
