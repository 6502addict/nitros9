# NitrOS-9 Level 1 : reconstruire les disquettes

Deux machines sont portées :

| Machine | Dossier | Démarrage |
|---|---|---|
| SWTPC S/09 (6809, SBUG 1.8) | `level1/swtpc` | `U` au prompt de SBUG |
| Tavernier 6809 (TAVBUG) | `level1/tavernier` | `X` au prompt de TAVBUG |

On obtient pour chacune un fichier `nitros9.dsk` : 40 cylindres, 2 faces,
10 secteurs de 256 octets, soit 204 800 octets. La disquette est amorçable.

**Les deux portages n'ont été essayés que dans l'émulateur `em`, pas sur les vraies machines.**

Cette aide est écrite pour Linux (Debian ou Ubuntu). Sous Windows, utilisez WSL
et travaillez dans votre répertoire Linux (`~`), pas dans `/mnt/c`, pour éviter
les problèmes de fins de ligne.

---

## 1. Les outils à installer (une seule fois)

Il faut `git`, un compilateur C, **lwasm** (l'assembleur, paquet LWTOOLS) et
**os9** (l'outil de gestion des images disque, paquet ToolShed).

### Paquets de base

```
sudo apt update
sudo apt install git build-essential curl
```

### lwasm (LWTOOLS 4.26)

```
cd ~
curl -LO https://www.lwtools.ca/releases/lwtools/lwtools-4.26.tar.gz
tar xzf lwtools-4.26.tar.gz
cd lwtools-4.26
make
sudo make install
```

### os9 (ToolShed)

```
cd ~
git clone https://github.com/nitros9project/toolshed
cd toolshed
make -C build/unix NO_COCOFUSE=1
sudo cp build/unix/os9/os9 /usr/local/bin/
```

`NO_COCOFUSE=1` évite la construction de `cocofuse`, inutile ici, qui réclame
les fichiers de développement de FUSE (erreur `fuse.h: No such file or directory`).

### Vérification

```
which lwasm os9
```

Les deux doivent répondre `/usr/local/bin/...`.

---

## 2. Récupérer les sources

```
cd ~
git clone -b swtpc https://github.com/6502addict/nitros9.git
cd nitros9
```

L'option `-b swtpc` est indispensable : les deux portages sont dans la branche
`swtpc`, pas dans `main`.

Il n'y a pas besoin de `make`, ni de construire le reste de NitrOS-9.

---

## 3. Disquette du SWTPC S/09

```
cd ~/nitros9/level1/swtpc
export NITROS9DIR=$HOME/nitros9
sh build.sh
sh mkdisk.sh
```

- `build.sh` assemble les modules du système et produit `nos9.s19`.
  Il doit finir par `nos9.s19 done`.
- `mkdisk.sh` assemble les commandes, crée l'image et la rend amorçable.
  Il doit finir par `nitros9.dsk done`.

**L'ordre compte** : `mkdisk.sh` utilise le résultat de `build.sh`.

### Si la carte horloge n'est pas dans le slot 4

L'horloge est une PT-6818 (MC146818). Par défaut elle est attendue en `$E04D`
(slot 4). Pour le slot 5 (`$E05D`) par exemple :

```
RTC=E05D sh build.sh
sh mkdisk.sh
```

---

## 4. Disquette du Tavernier

```
cd ~/nitros9/level1/tavernier
export NITROS9DIR=$HOME/nitros9
sh build.sh
sh mkdisk.sh
```

Même déroulement que pour le SWTPC.

---

## 5. Essayer dans `em`

**Il vous faut la version de `em` de Didier**, avec les configurations `nos9`
et les modifications faites pour ces portages (PT-6818 pour le SWTPC,
interruptions du MC6840 et du MC6850). Le dépôt NitrOS-9 ne les contient pas.

Copiez l'image dans le répertoire des disques de la machine, puis lancez
l'émulateur depuis son répertoire.

SWTPC :

```
cp ~/nitros9/level1/swtpc/nitros9.dsk ~/em/machines/swtpc/disks/
cd ~/em
./em swtpc/nos9
```

Au prompt `>` de SBUG, tapez `U`.

Tavernier :

```
cp ~/nitros9/level1/tavernier/nitros9.dsk ~/em/machines/tavernier/disks/
cd ~/em
./em tavernier/nos9
```

Au prompt de TAVBUG, tapez `X`.

`Ctrl-C` ramène au moniteur de l'émulateur.

### Une fois sur `OS9:`

```
dir
dir cmds
mdir
procs
free
mfree
setime
date -t
```

`setime` attend l'année sur quatre chiffres : `2026/12/29 16:30:00`.

Commandes présentes sur la disquette : `attr copy date del deldir dir dump echo
free ident link list load makdir mdir merge mfree procs rename setime sleep
unlink`, plus le shell qui est déjà en mémoire.

---

## 6. En cas de problème

| Message ou symptôme | Cause probable | Remède |
|---|---|---|
| `NITROS9DIR is not set` | variable absente | `export NITROS9DIR=$HOME/nitros9` |
| `lwasm: not found` | LWTOOLS pas installé | section 1 |
| `os9: not found` | ToolShed pas installé | section 1 |
| Pas de dossier `level1/swtpc` | branche `main` | `git checkout swtpc` |
| `too big : the image does not fit` | les modules dépassent la place disponible | vérifier les modifications apportées aux sources |

Pour récupérer les mises à jour :

```
cd ~/nitros9
git pull
```

puis relancez `build.sh` et `mkdisk.sh`.

---

## 7. Pour une vraie machine (rien n'a été essayé)

L'image est rangée piste par piste : cylindre 0 face 0, cylindre 0 face 1,
cylindre 1 face 0, etc.

**La numérotation des secteurs diffère entre les deux machines.** L'outil qui
écrit la disquette doit la respecter.

| Machine | Face 0 | Face 1 |
|---|---|---|
| SWTPC (comme FLEX) | secteurs 1 à 10 | secteurs 11 à 20 |
| Tavernier | secteurs 1 à 10 | secteurs 1 à 10 |

**SWTPC S/09**

- L'interruption de la carte série MP-S doit être reliée à la ligne IRQ.
- L'interruption de la PT-6818 doit l'être aussi (tick à 64 Hz).

**Tavernier**

- Le MC6840 (`$EB08`) donne le tick du système : son IRQ doit être reliée au 6809.
- Même chose pour l'IRQ du MC6850.
- Le réglage du timer suppose une horloge E à 1 MHz.
