# Décisions

Les choix faits quand la demande laissait une question ouverte.

## Éditeur

- Un document vide garde toujours un paragraphe, avec un identifiant fixe : deux Macs qui commencent le même document vide ne créent pas deux paragraphes.
- Maj+Entrée insère un retour à la ligne dans le même paragraphe.
- La première ligne d'un tableau est toujours l'en-tête. Son semi-gras vient du rendu, pas du texte.
- Entrée sur une image, un séparateur ou un saut de page sélectionné ouvre un paragraphe après l'objet, au lieu de l'effacer.
- La flèche du bas ou un clic sous un tableau, une image ou un séparateur final ouvre un paragraphe.
- Un triple clic sélectionne le texte du paragraphe, sans sa fin.
- Quand la sélection mélange plusieurs alignements, la barre montre celui du premier paragraphe.
- Le correcteur souligne, il ne remplace rien tout seul. Tirets automatiques, prédictions et outils d'écriture d'Apple sont coupés dans l'éditeur.
- Les images sont ramenées à 2400 pixels et 6 Mo au maximum.

## Fenêtre

- Une seule fenêtre et pas d'onglets. Ouvrir un fichier réutilise la fenêtre.
- « Fermer » (Cmd+W) est ajouté au menu Fichier.
- Fenêtre étroite : « Insérer » passe d'abord dans « … », puis « Listes », puis l'alignement. Le style et la mise en forme du texte restent toujours visibles.
- La fenêtre de réglages défile, car la section « Expéditeur » la rend trop haute.
- Au lancement, l'app rouvre le dernier document, sauf s'il est dans la corbeille.

## Lettres

- La date est alignée à droite. L'adresse et la signature commencent à 118 mm.
- Une lettre sans objet rempli s'appelle « Sans titre » tant que l'objet manque.
- Un lieu non rempli disparaît avec la virgule qui le suit.
- Avant une impression ou un export, l'app annonce le nombre de champs vides et propose de compléter, de continuer ou d'annuler.

## Import, export et collage

- Word : en-têtes, pieds de page, notes et zones de texte deviennent du texte simple. Ce qui n'a pas pu être repris est signalé.
- Markdown : couleurs, surlignages et taille des images n'existent pas dans ce format et sont perdus. Un saut de page devient une balise `div`. Les images sont incluses dans le fichier.
- Un document importé prend sa première ligne comme titre, pas le nom du fichier.
- Au collage, les couleurs de texte sont jetées avec les polices, les tailles et les fonds.
- Un tableau copié depuis un tableur devient un tableau. Du texte brut séparé par des tabulations reste du texte.

## Historique et synchronisation

- Avant une restauration, la version actuelle entre dans l'historique : on peut toujours revenir en arrière.
- Le nettoyage des images inutilisées a lieu une fois par lancement, après une synchronisation complète, ou tout de suite sans iCloud. Une image de moins de 24 heures n'est jamais supprimée.
- L'historique reste local. Un document supprimé définitivement perd aussi son historique.
- L'identifiant d'appareil est lié à la machine : un Mac cloné avec l'Assistant migration en reçoit un nouveau, sinon deux modifications du même paragraphe passeraient pour une seule.
- Les changements des autres Mac sont récupérés au lancement et à chaque retour dans l'app, sans attendre une notification.

## Assistants

- Un assistant lit et écrit en Markdown, bloc par bloc. Aucun outil ne réécrit un document entier : couleurs, surlignages, retraits et taille des images n'existent pas en Markdown et seraient perdus.
- Dans un bloc réécrit, les couleurs suivent leurs mots.
- Un champ de lettre vide s'écrit `{{Nom du champ}}`, dans les deux sens.
- Avant la première modification d'un assistant, le document entre dans l'historique. De nouveau après 10 minutes sans lui, ou après une modification à la main.
- Un document créé par un assistant ne prend pas la place de celui qui est affiché.
- Le champ de l'expéditeur s'appelle « Votre NPA et localité », pour ne pas le confondre avec celui du destinataire.

## Langues

- L'app est en français et en anglais. Elle suit la langue de macOS, qui se règle aussi app par app dans Réglages Système. Toute autre langue donne l'anglais.
- Les lettres, les dates, les guillemets automatiques, le correcteur et les documents d'exemple suivent la langue de l'app. Un document existant n'est jamais traduit.
- Les documents d'exemple anglais ont leurs propres identifiants : deux Macs dans deux langues ne mélangent pas leurs textes.
- Les outils donnés aux assistants restent décrits en français.
