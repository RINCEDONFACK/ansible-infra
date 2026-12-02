# Apprendre Ansible avec ce dépôt

Programme pour comprendre, puis savoir refaire seul, tout ce que contient `ansible-infra`. Chaque étape part d'un
fichier réel du dépôt : on lit, on comprend la notion, on la pratique, on vérifie.

**Durée indicative** : 4 semaines, à raison de 3 séances d'une heure et demie par semaine.
**Ce qu'il faut savoir avant** : se servir d'un terminal, se connecter en SSH, lire un fichier YAML.

---

## Où s'entraîner sans risque

Ne jamais faire ses essais sur le VPS de production. Deux possibilités :

| Terrain d'essai | Comment | Limites |
|---|---|---|
| Un second petit VPS jetable (Contabo, Hetzner…) | On le réinstalle depuis le panneau du fournisseur après chaque essai | Quelques euros par mois |
| Une machine virtuelle Ubuntu 24.04 sur le Mac (UTM, Multipass, VirtualBox) | Gratuit ; un instantané avant chaque essai, on y revient en cas de problème | Tout ce qui touche au réseau public (Let's Encrypt) ne marche pas |

Pour s'en servir, créer un inventaire d'essai à côté de celui de production :

```yaml
# inventories/lab/hosts.yml
web:
  hosts:
    lab-01:
      ansible_host: 192.168.64.10   # l'adresse de la machine d'essai
```

…copier `inventories/production/group_vars` dans `inventories/lab/`, puis lancer les commandes du `Makefile` avec
`INVENTORY=inventories/lab/hosts.yml` (ex. `make site INVENTORY=inventories/lab/hosts.yml`). Comme un VPS neuf, la
machine d'essai doit accepter root par clé sur le port 22 au départ (`ssh-copy-id root@<adresse>`).

---

## Semaine 1 : les bases

### Étape 1. Ce qu'est Ansible et comment il travaille

**À lire** : `README.md`, `ansible.cfg`, `Makefile`.

**Notions**
- **Nœud de contrôle** : la machine qui lance Ansible (ton Mac). Les serveurs n'ont rien d'Ansible installé, seulement
  SSH et Python. Ansible s'y connecte, envoie un petit programme Python par tâche, l'exécute, récupère le résultat.
- **Mode « push »** : c'est toi qui déclenches. L'inverse (`ansible-pull`) existe pour les très grands parcs.
- **Idempotence** : relancer un playbook ne change rien si le serveur est déjà dans l'état décrit. Le résultat d'une
  tâche est `ok` (rien à faire), `changed` (modifié) ou `failed`.
- **`ansible.cfg`** : les réglages du projet. Ici : où est l'inventaire, où sont les rôles, et les options SSH
  (`StrictHostKeyChecking=accept-new` : une clé d'hôte nouvelle est acceptée, une clé qui a changé est refusée).
- **`Makefile`** : des raccourcis (`make site`, `make check`), rien de magique ; ouvrir le fichier pour voir les vraies
  commandes.

**Exercice**
1. `ansible --version` : repérer la version et le fichier de configuration lu.
2. `ansible-config dump --only-changed` : voir ce que notre `ansible.cfg` change par rapport aux réglages par défaut.
3. Sur la machine d'essai : `ansible web -i inventories/lab/hosts.yml -m ping -u root`. Le module `ping` ne fait pas un
   ping réseau : il vérifie qu'Ansible peut se connecter et lancer Python.

**Pour vérifier que c'est acquis** : expliquer en deux phrases pourquoi le VPS n'a pas besoin d'Ansible installé.

### Étape 2. L'inventaire et les variables

**À lire** : `inventories/production/hosts.yml`, `inventories/production/group_vars/all/main.yml`,
`roles/*/defaults/main.yml`.

**Notions**
- **Inventaire** : la liste des serveurs, rangés en **groupes** (ici le groupe `web`, avec le serveur `vps-01`).
- **`group_vars/<groupe>/`** : variables valables pour tout un groupe ; `all` vaut pour tous les serveurs.
  `host_vars/<serveur>.yml` : variables propres à un seul serveur.
- **Variables de connexion** : `ansible_host`, `ansible_user`, `ansible_port`, `ansible_become_password`.
- **Priorité des variables**, de la plus faible à la plus forte (version simplifiée) :
  `defaults` d'un rôle → `group_vars` → `host_vars` → `set_fact` → `-e` en ligne de commande.
  C'est pour ça que les rôles mettent leurs valeurs par défaut dans `defaults/` : on peut toujours les remplacer.

**Le piège que nous avons rencontré** : une valeur passée par `-e ansible_port=22` est la plus forte de toutes ; un
`set_fact` ne peut plus la changer en cours de route. D'où la détection automatique du port dans
`playbooks/tasks/connect.yml` (voir étape 9) plutôt qu'un `-e`.

**Exercice**
1. `ansible-inventory --graph` puis `ansible-inventory --host vps-01` : voir les groupes et les variables
   calculées pour un serveur.
2. Ajouter `common_timezone: Europe/Paris` dans `inventories/lab/host_vars/lab-01.yml` et vérifier avec
   `ansible-inventory --host lab-01 -i inventories/lab/hosts.yml` que la valeur l'emporte sur celle du rôle.

### Étape 3. Playbooks, tâches et modules

**À lire** : `playbooks/site.yml`, `playbooks/bootstrap.yml`, `roles/common/tasks/main.yml`.

**Notions**
- **Playbook** : une liste de « plays » ; chaque play vise des serveurs (`hosts: web`) et y applique des tâches ou des
  rôles.
- **`import_playbook`** : `site.yml` enchaîne les autres playbooks, dans l'ordre.
- **Tâche** : un appel à un **module** avec ses paramètres. Toujours écrire le nom complet
  (`ansible.builtin.apt`, pas `apt`) : on sait d'où vient le module.
- **`become: true`** : les tâches tournent avec les droits root (via `sudo`).
- **`gather_facts: false` puis `ansible.builtin.setup`** : les « facts » sont les informations sur le serveur
  (système, version, adresses). On les collecte nous-mêmes, après avoir choisi le bon port de connexion.
- **`pre_tasks`, `roles`, `post_tasks`** : l'ordre d'exécution dans un play.

**Les modules utilisés dans ce dépôt**, à connaître :

| Module | Rôle | Exemple dans le dépôt |
|---|---|---|
| `apt` | installer, retirer, mettre à jour des paquets | `roles/common/tasks/main.yml` |
| `copy` | écrire un fichier (contenu fixe) | `20auto-upgrades`, `daemon.json` |
| `template` | écrire un fichier à partir d'un modèle Jinja2 | `roles/ssh/templates/00-hardening.conf.j2` |
| `lineinfile` | garantir une ligne dans un fichier | `UMASK 027`, `Storage=persistent` |
| `file` | dossiers, droits, propriétaires | `/home/deployer/apps`, droits des fichiers cron |
| `user`, `authorized_key` | comptes et clés SSH | `roles/bootstrap/tasks/main.yml` |
| `systemd`, `service` | démarrer, activer, redémarrer des services | `chrony`, `fail2ban`, `ssh.socket` |
| `ufw` | pare-feu | `roles/firewall/tasks/main.yml` |
| `sysctl` | réglages du noyau | `roles/sysctl/tasks/main.yml` |
| `mount` | points de montage et options | `/dev/shm` en `noexec` |
| `get_url`, `deb822_repository` | télécharger, déclarer un dépôt de paquets | `roles/docker/tasks/main.yml` |
| `command` | lancer une commande quand aucun module n'existe | `docker network create`, `docker compose up` |
| `stat`, `reboot` | tester un fichier, redémarrer et attendre | redémarrage après un nouveau noyau |
| `wait_for`, `wait_for_connection` | attendre un port, attendre que SSH réponde | `playbooks/tasks/connect.yml`, rôle `ssh` |
| `set_fact`, `meta` | variables calculées, actions spéciales (`reset_connection`, `flush_handlers`) | rôle `ssh` |
| `listen_ports_facts`, `debug` | lister les ports ouverts, afficher une valeur | fin de `site.yml` |

**Exercice**
1. `ansible-doc ansible.builtin.lineinfile` : lire la documentation d'un module directement dans le terminal.
2. Écrire un petit playbook `essai.yml` qui installe `htop` avec `apt` sur la machine d'essai ; le lancer deux fois :
   `changed` la première fois, `ok` la seconde. C'est l'idempotence.
3. `ansible-playbook playbooks/site.yml --list-tasks` : la liste de toutes les tâches, dans l'ordre.

---

## Semaine 2 : organiser et sécuriser

### Étape 4. Les rôles

**À lire** : l'arborescence de `roles/`, puis `roles/fail2ban/` en entier (le plus court).

**Notions**
- **Rôle** : une brique réutilisable, rangée par convention :
  `tasks/main.yml` (ce qu'il fait), `defaults/main.yml` (ses valeurs par défaut), `handlers/main.yml` (ses
  redémarrages), `templates/` (ses modèles de fichiers).
- **Préfixer les variables d'un rôle** par son nom (`common_timezone`, `traefik_network`) : ansible-lint l'exige, et
  on évite qu'un rôle écrase par mégarde la variable d'un autre.
- Un rôle ne doit faire qu'une chose : ici `firewall` ne touche pas à SSH, `ssh` ne touche pas à fail2ban.

**Exercice** : créer sur la machine d'essai un rôle `motd` qui écrit un message d'accueil dans `/etc/motd` à partir
d'un modèle, avec le nom du serveur (`{{ inventory_hostname }}`). L'ajouter à un playbook d'essai.

### Étape 5. Les handlers

**À lire** : `roles/fail2ban/handlers/main.yml`, `roles/docker/handlers/main.yml`, et les `notify:` qui les appellent.

**Notions**
- **Handler** : une tâche qui ne s'exécute que si une autre tâche l'a **notifiée** (`notify:`) **et** a changé
  quelque chose. Exemple : fail2ban n'est redémarré que si sa configuration a réellement changé.
- Les handlers s'exécutent à la fin du play, une seule fois, même s'ils ont été notifiés plusieurs fois.
- **`meta: flush_handlers`** les exécute tout de suite : dans le rôle `docker`, il faut que Docker ait redémarré avec
  sa nouvelle configuration **avant** de démarrer Traefik.

**Exercice** : dans le rôle `motd` de l'étape 4, ajouter un handler qui affiche un message (`debug`) quand le fichier
change. Lancer deux fois : le handler ne tourne que la première fois.

### Étape 6. Les modèles Jinja2 et les filtres

**À lire** : `roles/ssh/templates/00-hardening.conf.j2`, `roles/fail2ban/templates/jail.local.j2`,
`roles/traefik/templates/docker-compose.yml.j2`.

**Notions**
- `{{ variable }}` insère une valeur ; `{% if … %} … {% endif %}` n'écrit un bloc que sous condition (l'adresse
  e-mail Let's Encrypt dans le modèle Traefik).
- **Filtres** utilisés dans le dépôt :
  `default` (valeur de repli), `lower`, `expanduser` (`~` → `/Users/…`), `dict2items` (parcourir un dictionnaire,
  rôle `sysctl`), `hash('sha1')`, `password_hash('sha512', sel)` (empreinte du mot de passe admin, rôle `bootstrap`).
- **Guillemets** : une valeur YAML qui commence par `{{` doit être entre guillemets. À l'intérieur de guillemets
  doubles, utiliser des apostrophes : `"{{ ansible_facts['distribution'] }}"`. Mettre des guillemets doubles des deux
  côtés casse le fichier (erreur que nous avons faite, puis corrigée).
- Les **facts** se lisent par `ansible_facts['distribution']` ; l'ancienne forme `ansible_distribution` disparaîtra
  dans Ansible 2.24 (c'étaient les avertissements « DEPRECATION » du premier passage).

**Exercice** : `ansible lab-01 -i inventories/lab/hosts.yml -m ansible.builtin.setup -a 'filter=ansible_distribution*'`
pour voir les facts ; puis écrire un modèle qui affiche le système et sa version.

### Étape 7. Les secrets avec Ansible Vault

**À lire** : `Makefile` (cibles `vault`, `site`), `inventories/production/group_vars/all/main.yml`
(`ansible_become_password`). Le fichier `vault.yml` est chiffré : l'ouvrir avec `make vault`.

**Notions**
- **Vault** chiffre un fichier en AES-256. Il peut être commité : sans le mot de passe, il est illisible.
- `ansible-vault create | edit | view | rekey` ; `--ask-vault-pass` ou un fichier de mot de passe (`.vault_pass`,
  exclu de git).
- Convention : les variables secrètes commencent par `vault_` et sont recopiées dans des variables normales
  (`ansible_become_password: "{{ vault_admin_password }}"`) : on voit dans `main.yml` qu'une valeur existe sans voir
  la valeur.
- `no_log: true` empêche une tâche d'écrire ses paramètres dans la sortie (création du compte admin).

**Le piège que nous avons rencontré** : `failed to combine variables, expected dicts but got … _AnsibleTaggedStr`.
Le vault contenait du texte et non une ligne `nom: valeur` (espace manquant après les deux-points, ou caractère
spécial en début de valeur). La forme sûre : `vault_admin_password: 'le mot de passe'`.

**Exercice** : sur l'inventaire d'essai, créer un vault avec une variable `vault_motd_secret`, l'utiliser dans le
rôle `motd`, et vérifier avec `ansible-vault view` puis `cat` (le fichier brut est illisible).

---

## Semaine 3 : le durcissement du serveur

### Étape 8. Comptes, mises à jour et surface d'attaque

**À lire** : `roles/bootstrap/tasks/main.yml`, `roles/common/tasks/main.yml`.

**Notions**
- Deux comptes aux rôles distincts : **`admin`** (toi : sudo, mot de passe pour sudo et la console VNC) et
  **`deployer`** (le pipeline GitHub : Docker uniquement, pas de sudo, pas de mot de passe).
- `exclusive: true` sur `authorized_key` : toute clé non déclarée dans Ansible est retirée.
- Journal sudo (`/etc/sudoers.d/10-logging`), validé par `visudo -cf %s` avant d'être mis en place : une erreur dans
  sudoers peut retirer l'accès à sudo.
- Mises à jour automatiques de sécurité, redémarrage quand `/var/run/reboot-required` existe.
- `UMASK 027` : les nouveaux fichiers ne sont plus lisibles par « les autres ». Effet de bord réel : le script
  d'initialisation PostgreSQL copié par le pipeline n'était plus lisible par l'utilisateur `postgres` du conteneur ;
  le pipeline de siteweb fait donc `chmod -R a+rX deploy/postgres`.

**Exercice** : lancer `make bootstrap INVENTORY=inventories/lab/hosts.yml`, puis vérifier sur la machine d'essai :
`id admin`, `id deployer`, `sudo -l` en admin, `cat /etc/login.defs | grep UMASK`.

### Étape 9. SSH, l'étape où l'on peut se fermer la porte

**À lire** : `playbooks/tasks/connect.yml`, `roles/ssh/tasks/main.yml`, `roles/ssh/templates/00-hardening.conf.j2`.

**Notions**
- **L'ordre compte** : le compte admin et sa clé existent → le test de connexion admin réussit → le pare-feu a ouvert le
  nouveau port → alors seulement root et les mots de passe sont refusés.
- **`validate: /usr/sbin/sshd -t -f %s`** : sshd vérifie le fichier avant qu'il soit mis en place. Une faute de frappe
  fait échouer la tâche au lieu de te bloquer dehors.
- **Fichier `sshd_config.d/00-…`** : sshd garde la **première** valeur lue ; `00-` passe avant le `50-cloud-init.conf`
  du fournisseur, qui réactive parfois les mots de passe.
- **Ubuntu 24.04 et `ssh.socket`** : SSH y est démarré par systemd à la demande. Changer `Port` ne suffit pas : il
  faut `daemon-reload` puis redémarrer `ssh.socket`. Le rôle détecte les deux cas.
- **La reconnexion** : après le changement, `set_fact` (port 2222, compte admin) + `meta: reset_connection` +
  `wait_for_connection`.
- **`connect.yml`** : au début de chaque playbook, on teste si le port 2222 répond. Si oui, le serveur est durci et on
  se connecte en admin ; sinon, en root sur 22. Les deux changements arrivent dans le même redémarrage de sshd, donc le
  port suffit à savoir où l'on en est.
- **Algorithmes restreints** : seulement des algorithmes modernes. Ils ont été testés avec le `ssh` du Mac et avec
  `drone-ssh`, le programme qu'utilise `appleboy/ssh-action` dans le pipeline.

**Exercice** (machine d'essai uniquement, avec la console de la VM ouverte à côté) :
1. `make security INVENTORY=inventories/lab/hosts.yml`.
2. `sudo sshd -T | grep -E '^(port|permitrootlogin|passwordauthentication|allowusers) '` : la configuration réellement
   appliquée.
3. Volontairement, mettre une faute dans le modèle (`PermitRootLogin peutetre`) et relancer : la tâche échoue grâce à
   `validate`, et SSH continue de fonctionner. Corriger.

### Étape 10. Pare-feu, fail2ban, noyau

**À lire** : `roles/firewall/`, `roles/fail2ban/`, `roles/sysctl/`.

**Notions**
- **ufw** : entrant refusé par défaut, sortant autorisé ; SSH en `limit` (plus de 6 tentatives en 30 s → adresse
  bloquée) ; IPv6 filtré aussi (`IPV6=yes`).
- **Le piège Docker** : Docker écrit ses propres règles iptables et **contourne ufw** pour les ports publiés. Un
  conteneur publié en `-p 5432:5432` serait joignable depuis Internet malgré ufw. Règle : ne publier que Traefik
  (80, 443) ; tout le reste sur des réseaux Docker internes, ou sur `127.0.0.1`.
- **fail2ban** : lit le journal de SSH et bannit une adresse après 3 échecs en 10 minutes, pour 1 heure.
- **sysctl** : réglages du noyau (protection SYN flood, paquets usurpés, ASLR…). On ne met **pas**
  `net.ipv4.ip_forward = 0` : Docker en a besoin.

**Exercice** : sur la machine d'essai, `sudo ufw status verbose`, `sudo fail2ban-client status sshd`,
`sysctl kernel.kptr_restrict`. Puis, depuis une autre machine, faire 4 connexions SSH ratées et constater le
bannissement (`sudo fail2ban-client set sshd unbanip <ip>` pour le lever).

---

## Semaine 4 : Docker, Traefik, qualité et dépannage

### Étape 11. Docker et Traefik

**À lire** : `roles/docker/tasks/main.yml`, `roles/traefik/` en entier ; dans siteweb, `deploy/docker-compose.yml`
(les `labels`).

**Notions**
- La clé du dépôt Docker est téléchargée **une seule fois**, avec 3 essais (`retries`, `until`) : lors d'un passage,
  une coupure réseau (`Connection reset by peer`) avait arrêté le playbook.
- Rotation des journaux des conteneurs (`daemon.json`) : sans elle, les journaux finissent par remplir le disque.
- **Traefik** est le point d'entrée unique : il écoute sur 80 et 443, lit les `labels` des conteneurs sur le réseau
  `app-net` et route selon le nom de domaine et le chemin (`/api` vers l'API, le reste vers le site).
- **Let's Encrypt** : Traefik obtient et renouvelle seul le certificat (défi HTTP sur le port 80), le garde dans le
  volume `traefik-letsencrypt`, et redirige tout HTTP vers HTTPS.
- **Version** : Traefik v3.6 minimum, les versions antérieures ne savent pas parler à Docker 29.
- **Séparation des responsabilités** : Ansible prépare le serveur (Docker, Traefik) ; le pipeline de chaque application
  déploie l'application. D'où l'ordre à respecter : d'abord Ansible, ensuite le code qui en dépend (le déploiement
  HTTPS avait échoué parce que Traefik n'écoutait pas encore sur 443).

**Exercice** : sur le VPS, en `deployer` : `docker ps`, `docker network inspect app-net`, `docker logs traefik`.
Repérer dans les journaux de Traefik l'obtention du certificat.

### Étape 12. La qualité : lint, simulation, idempotence

**À lire** : `.ansible-lint`, `requirements.yml`, cible `check` du `Makefile`.

**Notions**
- `ansible-playbook … --syntax-check` : la syntaxe seulement.
- `ansible-lint` : les bonnes pratiques ; le dépôt passe le profil le plus exigeant, `production`.
- `make check` (`--check --diff`) : simulation, montre ce qui changerait. **Pas sur un serveur neuf** : les tâches
  dépendent les unes des autres (le compte admin n'existe pas encore, le dépôt Docker non plus…).
- **Un serveur conforme donne `changed=0`** : toute ligne `changed` lors d'un passage de contrôle signale une
  modification faite à la main depuis le dernier passage (une « dérive »).
- `changed_when` / `failed_when` : dire à Ansible quand une commande (`command`) a vraiment changé ou échoué
  (rôle `traefik`).

**Exercice** : `make lint` ; puis sur la machine d'essai, modifier à la main `/etc/fail2ban/jail.local` et lancer
`make check INVENTORY=inventories/lab/hosts.yml` : repérer la dérive dans le `--diff`, puis `make site` (même
inventaire) pour la corriger.

### Étape 13. Dépanner

**Outils**
- `-v`, `-vv`, `-vvv` : de plus en plus de détails (`-vvv` montre la connexion SSH).
- `--start-at-task "nom de la tâche"` : reprendre au milieu.
- `--limit vps-01` : un seul serveur.
- `ansible web -m ansible.builtin.command -a 'uptime'` : une commande ponctuelle sur tous les serveurs.

**Lire une erreur** : chercher la ligne `fatal:` et le bloc `Origin:` (fichier et ligne de la tâche), puis le
`msg`. Les incidents réels de ce projet, à relire comme cas d'école :

| Erreur | Cause | Solution |
|---|---|---|
| `Timeout when waiting for …:2222` puis `...ignoring` | Normal : détection du port sur un serveur neuf | Rien à faire |
| `expected dicts but got … _AnsibleTaggedStr` | Vault mal formé | `vault_admin_password: '…'` |
| `Could not fetch signed_by key … Connection reset` | Coupure réseau passagère | Téléchargement unique avec `retries` |
| `ECONNREFUSED …:443` dans le pipeline siteweb | Code HTTPS déployé avant la mise à jour de Traefik | Ansible d'abord, puis le pipeline |
| `DEPRECATION WARNING: INJECT_FACTS_AS_VARS` | Ancienne écriture des facts | `ansible_facts['…']` |

**Exercice** : `ansible-playbook -vvv -i inventories/lab/hosts.yml --ask-vault-pass playbooks/site.yml` et
retrouver dans la sortie la commande SSH exacte utilisée par Ansible.

---

## Pour aller plus loin

1. **Des tags** : ajouter `tags: [ssh]`, `tags: [docker]`… aux rôles dans les playbooks, pour lancer une partie
   seulement (`--tags docker`).
2. **Un inventaire `staging`** : copie de `inventories/production`, pour tester avant la production.
3. **ansible-lint dans GitHub Actions** : un workflow qui lance `ansible-lint` à chaque pull request sur ce dépôt.
4. **Molecule** : tester chaque rôle dans un conteneur ou une VM jetable (simple pour `common` ou `docker`, difficile
   pour `firewall` et `ssh`).
5. **Le rôle `backup`** : sauvegardes chiffrées hors du serveur avec restic, planifiées par un timer systemd.
6. **Terraform** : créer le serveur lui-même par du code, avant qu'Ansible le configure.

## Références

- Documentation officielle : https://docs.ansible.com
- Index des modules : https://docs.ansible.com/ansible/latest/collections/index_module.html
- Priorité des variables : https://docs.ansible.com/ansible/latest/playbook_guide/playbooks_variables.html
- Ansible Vault : https://docs.ansible.com/ansible/latest/vault_guide/index.html
- ansible-lint : https://ansible.readthedocs.io/projects/lint/
- Dans le terminal : `ansible-doc <module>` (ex. `ansible-doc community.general.ufw`)

## Grille d'autoévaluation

Le programme est acquis quand tu sais, sans regarder :

- [ ] expliquer la différence entre un rôle, un playbook, une tâche et un module ;
- [ ] dire où mettre une variable pour qu'elle s'applique à un seul serveur, et laquelle l'emporte ;
- [ ] écrire un rôle avec `defaults`, `tasks`, `handlers` et un modèle ;
- [ ] créer et modifier un vault, et l'utiliser dans un playbook ;
- [ ] expliquer pourquoi l'ordre firewall → ssh compte, et à quoi sert `validate` ;
- [ ] expliquer pourquoi Docker contourne ufw, et comment s'en protéger ;
- [ ] lire une erreur `fatal:` et retrouver la tâche en cause ;
- [ ] vérifier qu'un serveur n'a pas dérivé (`make check` → `changed=0`) ;
- [ ] préparer un nouveau VPS de bout en bout avec ce dépôt.

---

## Annexe : les mêmes rôles sur les serveurs AWS

Les serveurs créés par [terraform-infra](https://github.com/RINCEDONFACK/terraform-infra) se configurent avec les mêmes
rôles et les mêmes playbooks. Seul l'inventaire change : `inventories/aws/`.

**À lire** : `inventories/aws/aws_ec2.yml`, `inventories/aws/group_vars/all/main.yml`, `playbooks/tasks/connect.yml`.

**Notions**
- **Inventaire dynamique** : au lieu d'écrire les adresses IP, le plugin `amazon.aws.aws_ec2` demande à AWS la liste
  des serveurs qui portent l'étiquette `AnsibleGroup=web`. Un serveur ajouté par l'Auto Scaling apparaît tout seul.
- **SSH par AWS Systems Manager** : les serveurs n'ont pas d'adresse publique ni de port SSH ouvert. `ProxyCommand`
  fait passer la connexion SSH par l'agent SSM du serveur. Le reste (root sur 22, puis admin sur 2222) ne change pas.
- **Traefik derrière un load balancer** : le load balancer AWS fait le HTTPS ; Traefik reçoit du HTTP sur le port 80 et
  répond à `/ping` pour le contrôle de santé (`traefik_tls: false`).

**Exercice**
1. `ansible-inventory -i inventories/aws/aws_ec2.yml --graph` : voir les serveurs trouvés et leurs groupes.
2. `make check INVENTORY=inventories/aws/aws_ec2.yml` après un premier `make site` : rien ne doit changer.

**Pour vérifier que c'est acquis** : expliquer pourquoi on n'a pas besoin d'ouvrir le port 22 dans les security groups.
