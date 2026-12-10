Ce script PowerShell est un lanceur portable avec interface graphique (WinForms) conçu pour l'émulateur de jeux d'arcade LaserDisc Hypseus Singe (ou Daphne), spécifiquement configuré pour le catalogue American Laser Games.
Il automatise toute la préparation technique nécessaire pour lancer les jeux d'un simple clic sans se soucier de la ligne de commande ni de la configuration des fichiers.

1. Structure portable et auto-configuration

Dès son lancement, le script s'adapte à l'emplacement depuis lequel il est exécuté ($AppRoot) afin de fonctionner sur n'importe quel disque ou clé USB :
• Création de l'arborescence : Il vérifie et crée au besoin les dossiers .\etc\hypseus, .\etc\xpadder, .\var\hypseus, .\var\log et .\usr\share\games\alg.
• Détection de l'émulateur : Si hypseus.exe n'est pas à l'emplacement par défaut, il le recherche automatiquement dans tous les sous-dossiers.
• Catalogue XML par défaut : Si le fichier American Laser Games.xml (format HyperSpin) est absent, il en génère un automatiquement contenant les 9 classiques du studio (Mad Dog McCree, Crime Patrol, Who Shot Johnny Rock?, etc.).

2. Scan intelligent et réparation des jeux

• Détection multi-formats : La fonction Get-GamesCatalog analyse le dossier des jeux pour associer chaque titre à ses fichiers et affiche leur état dans la liste :
	• [OK - SINGE] : Jeu prêt avec un framefile (.txt) et un script Lua (.singe).
	• [OK - VLDP] : Jeu vidéo LaserDisc sans script Singe.
	• [ZIP] : Archive détectée (le script la décompressera automatiquement au premier lancement).
	• [MANQUANT] : Fichiers introuvables.
• Correction automatique des chemins (Repair-SingeScripts) : Les scripts .singe téléchargés contiennent souvent des chemins absolus codés en dur (ex: C:\Hyperspin\Games\...). Le script crée une sauvegarde .bak et remplace ces chemins par un chemin relatif (singe/).
• Jonction NTFS dynamique : Pour que Hypseus trouve toujours les données sans copier des gigaoctets de vidéos, le script crée un lien symbolique (jonction) singe dans le dossier de l'émulateur pointant vers le répertoire des jeux.

3. Interface graphique et modes de contrôle

L'interface visuelle (stylisée aux couleurs de Fedora Remix avec le logo Sinden Lightgun intégré en Base64) permet de choisir son périphérique avant de lancer la partie :
• Lightgun : Active la gestion multi-souris brute (-manymouse) et masque le viseur à l'écran (-nocrosshair).
• Souris / Trackball : Active -manymouse tout en conservant le réticule de visée.
• Joypad Arcade : Lance Xpadder en arrière-plan avec le profil alg.xpadderprofile pour convertir la manette en touches clavier/souris, puis le ferme proprement à la sortie du jeu.
• Génération des contrôles : À chaque lancement, il réécrit le fichier hypinput.ini avec les touches SDL2 standardisées (5 pour les crédits, 1 pour démarrer, Échap pour quitter).

4. Exécution et journalisation en direct

• Mode fenêtré : Une case à cocher permet de retirer l'argument -fullscreen à la volée pour tester un jeu en fenêtre.
• Logs temps réel : Au lieu de figer la fenêtre pendant le jeu, le script lit la sortie standard et les erreurs de hypseus.exe de manière asynchrone et les affiche dans la console intégrée en bas de l'écran. À la fermeture, il déplace le fichier hypseus.log dans .\var\log.
