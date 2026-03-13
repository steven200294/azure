# Déploiement Infrastructure Azure avec Terraform — Flask App

## Architecture

```
Azure
├── Resource Group
├── Virtual Network (VNet)
│   ├── Subnet public  → VM Ubuntu + Flask
│   └── Subnet db      → PostgreSQL Flexible Server
├── VM Linux (Ubuntu 22.04)
│   └── Flask API (port 5000) via Gunicorn
├── Azure Blob Storage
│   ├── Container: static-files
│   ├── Container: images
│   └── Container: logs
└── PostgreSQL Flexible Server
    └── Base de données: flaskapp_db
```

## Prérequis

- [Terraform](https://developer.hashicorp.com/terraform/install) >= 1.0
- [Azure CLI](https://learn.microsoft.com/fr-fr/cli/azure/install-azure-cli) installé et configuré
- Un abonnement Azure actif

## Étape 1 — Configurer Azure

### Connexion à Azure
```bash
az login
az account show   # vérifier le subscription_id
```

### Créer un Service Principal (pour Terraform)
```bash
az ad sp create-for-rbac \
  --name "terraform-flaskapp" \
  --role Contributor \
  --scopes /subscriptions/<SUBSCRIPTION_ID>
```
Copier les valeurs retournées (`appId`, `password`, `tenant`) dans `terraform.tfvars`.

## Étape 2 — Configurer Terraform

```bash
cd terraform

# Copier et remplir le fichier de variables
cp terraform.tfvars.example terraform.tfvars
nano terraform.tfvars   # remplir avec vos valeurs
```

## Étape 3 — Déployer l'infrastructure

```bash
cd terraform

# Initialiser Terraform
terraform init

# Vérifier le plan
terraform plan

# Déployer
terraform apply
```

Après le déploiement, les outputs affichent :
- `vm_public_ip` → IP de la VM
- `flask_app_url` → URL de l'application
- `storage_account_name` → Nom du compte de stockage

## Étape 4 — Tester l'application

```bash
# Attendre ~3 minutes que le script de provisioning se termine
# puis tester :

# Health check
curl http://<VM_IP>:5000/health

# Lister les fichiers
curl http://<VM_IP>:5000/files

# Uploader un fichier
curl -X POST http://<VM_IP>:5000/files/upload \
  -F "file=@image.png" \
  -F "description=Mon image de test"

# Télécharger un fichier (ID=1)
curl http://<VM_IP>:5000/files/1/download -o fichier_telecharge.png

# Modifier la description
curl -X PUT http://<VM_IP>:5000/files/1 \
  -H "Content-Type: application/json" \
  -d '{"description": "Nouvelle description"}'

# Supprimer un fichier
curl -X DELETE http://<VM_IP>:5000/files/1
```

## Étape 5 — Détruire l'infrastructure

```bash
cd terraform
terraform destroy
```

## Structure du projet

```
.
├── terraform/
│   ├── provider.tf        # Configuration du provider Azure
│   ├── main.tf            # Ressources Azure (VM, Storage, DB, Réseau)
│   ├── variables.tf       # Déclaration des variables
│   ├── outputs.tf         # Outputs (IP, URLs, noms)
│   └── terraform.tfvars.example
├── backend/
│   ├── app.py             # Application Flask avec CRUD
│   ├── requirements.txt   # Dépendances Python
│   └── .env.example       # Variables d'environnement
├── scripts/
│   └── setup.sh           # Script de provisioning de la VM
└── README.md
```

## API Endpoints

| Méthode | Route | Description |
|---------|-------|-------------|
| GET | `/` | Status de l'API |
| GET | `/health` | Health check (API + BDD) |
| GET | `/files` | Lister tous les fichiers |
| POST | `/files/upload` | Uploader un fichier |
| GET | `/files/<id>` | Métadonnées d'un fichier |
| GET | `/files/<id>/download` | Télécharger un fichier |
| PUT | `/files/<id>` | Modifier la description |
| DELETE | `/files/<id>` | Supprimer un fichier |
