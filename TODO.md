# TODO
## Parsing et Configuration :
1. Parser le fichier FileSync.yaml en bash
2. Créer le script principal bin/bsync
3. Configurer la destination NAS (variable/config)

## Interface CLI :
4. Gérer les arguments CLI (--dry-run, -l label)
5. Créer un mode verbeux avec progression

## Logique de synchronisation :
6. Implémenter la fonction de synchronisation rsync
7. Gérer l'expansion des chemins avec tilde (~)
8. Construire les règles d'exclusion pour rsync

## Robustesse :
9. Valider la configuration avant sync
10. Ajouter la gestion des logs et erreurs
