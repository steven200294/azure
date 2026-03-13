from flask import Flask, request, jsonify
from flask_sqlalchemy import SQLAlchemy
from azure.storage.blob import BlobServiceClient
from dotenv import load_dotenv
from datetime import datetime
import os

load_dotenv()

app = Flask(__name__)

# ============================================================
# Configuration base de données PostgreSQL
# ============================================================
app.config["SQLALCHEMY_DATABASE_URI"] = os.getenv(
    "DATABASE_URL", "postgresql://dbadmin:password@localhost/flaskapp_db"
)
app.config["SQLALCHEMY_TRACK_MODIFICATIONS"] = False
db = SQLAlchemy(app)

# ============================================================
# Configuration Azure Blob Storage
# ============================================================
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


# ============================================================
# Modèle de données (métadonnées des fichiers)
# ============================================================
class FileMetadata(db.Model):
    __tablename__ = "file_metadata"

    id          = db.Column(db.Integer, primary_key=True)
    filename    = db.Column(db.String(255), nullable=False)
    blob_name   = db.Column(db.String(255), nullable=False, unique=True)
    size_bytes  = db.Column(db.Integer)
    content_type = db.Column(db.String(100))
    uploaded_at = db.Column(db.DateTime, default=datetime.utcnow)
    description = db.Column(db.Text)

    def to_dict(self):
        return {
            "id":           self.id,
            "filename":     self.filename,
            "blob_name":    self.blob_name,
            "size_bytes":   self.size_bytes,
            "content_type": self.content_type,
            "uploaded_at":  self.uploaded_at.isoformat(),
            "description":  self.description,
        }


# ============================================================
# ROUTES
# ============================================================

@app.route("/")
def index():
    return jsonify({
        "message": "Flask API opérationnelle !",
        "status":  "ok",
        "version": "1.0.0"
    })


@app.route("/health")
def health():
    try:
        db.session.execute(db.text("SELECT 1"))
        db_status = "connected"
    except Exception:
        db_status = "error"
    return jsonify({"status": "healthy", "database": db_status})


# ============================================================
# CRUD Fichiers — Azure Blob Storage
# ============================================================

@app.route("/files", methods=["GET"])
def list_files():
    """Lister tous les fichiers depuis la BDD et le Blob Storage."""
    files = FileMetadata.query.all()
    return jsonify({"files": [f.to_dict() for f in files], "count": len(files)})


@app.route("/files/upload", methods=["POST"])
def upload_file():
    """Uploader un fichier vers Azure Blob Storage et sauvegarder les métadonnées."""
    if "file" not in request.files:
        return jsonify({"error": "Aucun fichier fourni"}), 400

    file = request.files["file"]
    if file.filename == "":
        return jsonify({"error": "Nom de fichier vide"}), 400

    description = request.form.get("description", "")

    try:
        # Upload vers Azure Blob Storage
        blob_client = get_blob_client()
        container_client = blob_client.get_blob_client(
            container=CONTAINER_NAME, blob=file.filename
        )
        file_content = file.read()
        container_client.upload_blob(file_content, overwrite=True)

        # Sauvegarder les métadonnées en base
        metadata = FileMetadata(
            filename=file.filename,
            blob_name=file.filename,
            size_bytes=len(file_content),
            content_type=file.content_type,
            description=description,
        )
        db.session.add(metadata)
        db.session.commit()

        return jsonify({
            "message":  f"Fichier '{file.filename}' uploadé avec succès",
            "metadata": metadata.to_dict()
        }), 201

    except Exception as e:
        db.session.rollback()
        return jsonify({"error": str(e)}), 500


@app.route("/files/<int:file_id>", methods=["GET"])
def get_file_metadata(file_id):
    """Récupérer les métadonnées d'un fichier par son ID."""
    metadata = FileMetadata.query.get_or_404(file_id)
    return jsonify(metadata.to_dict())


@app.route("/files/<int:file_id>/download", methods=["GET"])
def download_file(file_id):
    """Télécharger un fichier depuis Azure Blob Storage."""
    metadata = FileMetadata.query.get_or_404(file_id)
    try:
        blob_client = get_blob_client()
        container_client = blob_client.get_blob_client(
            container=CONTAINER_NAME, blob=metadata.blob_name
        )
        data = container_client.download_blob().readall()
        return data, 200, {
            "Content-Disposition": f"attachment; filename={metadata.filename}",
            "Content-Type": metadata.content_type or "application/octet-stream"
        }
    except Exception as e:
        return jsonify({"error": str(e)}), 404


@app.route("/files/<int:file_id>", methods=["PUT"])
def update_file(file_id):
    """Mettre à jour la description d'un fichier."""
    metadata = FileMetadata.query.get_or_404(file_id)
    data = request.get_json()
    if "description" in data:
        metadata.description = data["description"]
    db.session.commit()
    return jsonify({"message": "Métadonnées mises à jour", "metadata": metadata.to_dict()})


@app.route("/files/<int:file_id>", methods=["DELETE"])
def delete_file(file_id):
    """Supprimer un fichier du Blob Storage et de la BDD."""
    metadata = FileMetadata.query.get_or_404(file_id)
    try:
        # Suppression dans Azure Blob Storage
        blob_client = get_blob_client()
        container_client = blob_client.get_blob_client(
            container=CONTAINER_NAME, blob=metadata.blob_name
        )
        container_client.delete_blob()

        # Suppression en base
        db.session.delete(metadata)
        db.session.commit()

        return jsonify({"message": f"Fichier '{metadata.filename}' supprimé avec succès"})

    except Exception as e:
        db.session.rollback()
        return jsonify({"error": str(e)}), 500


# ============================================================
# Initialisation de la base de données
# ============================================================
with app.app_context():
    db.create_all()

if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000, debug=True)
