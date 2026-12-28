/* Rivals : inscrit le dossier scripts/ de ce mod auprès de VISE, et dit au script quelle sauvegarde du jeu est
 * chargée ou enregistrée ; et met le nom du rival à la place de « Stranger » dans le ciblage du jeu, puis « Spare » à
 * la place de « Greet » tant qu'il se rend. L'action du jeu reste la même. Enfin, met sa fiche dans la bulle de la carte.
 * Les sauvegardes et le journal ne sont que lus.
 *
 * - Chargement : PengVIn écrit « game save: reading story data slot=SARC0015 » dans son journal de partie
 *   (~/.local/state/PengVIn/runs/last.log). On lit ce qui s'y ajoute depuis le lancement du jeu.
 * - Enregistrement : chaque emplacement est un dossier SARC0015~.../v<n>/ ; un <n> plus grand (avec son manifest)
 *   est un enregistrement terminé. Le dossier des sauvegardes est celui dont ce processus tient « instance.lock ».
 *
 * Le script reçoit l'événement VISE « rivals.saves » à chaque changement, et toutes les 5 s.
 * mod.toml doit contenir requires = ["vise"].
 *
 * Compiler : cc -shared -fPIC -O2 -Wall -Wextra -fvisibility=hidden rivals.c -o ../librivals.so
 */
#define _GNU_SOURCE
#include "pengvin_mod.h"
#include <dirent.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#define LOG(h, niveau, texte) (h)->log((h)->ctx, (niveau), PENGVIN_UTF8_LIT(texte))
#define MAX_EMPLACEMENTS 64
#define MARQUE "reading story data slot="

typedef struct { char nom[16]; long version; } emplacement_t;

static const pengvin_host_api_t *hote;
static emplacement_t lus[MAX_EMPLACEMENTS];
static int nombre;
static bool deja_lus;
static char racine[3072]; /* <sauvegardes>/<titre>/saves */
static int journal = -1;
static off_t place;
static char reste[512]; /* fin de ligne incomplète */
static size_t n_reste;
static long chargements, enregistrements;
static char charge[16], ecrit[16];
static long v_charge, v_ecrit;
static double attente, battement = 5;

static bool nom_valide(const char *s) {
    return strlen(s) == 8 && !strncmp(s, "SARC", 4) && strspn(s + 4, "0123456789") == 4;
}

static bool sous_dossier(char *chemin, size_t taille, const struct dirent *e) {
    if (e->d_name[0] == '.') return false;
    const size_t n = strlen(chemin);
    return snprintf(chemin + n, taille - n, "/%s", e->d_name) < (int)(taille - n);
}

static void trouver_racine(void) {
    DIR *d = opendir("/proc/self/fd");
    if (!d) return;
    const struct dirent *e;
    while (!racine[0] && (e = readdir(d))) {
        char lien[64], cible[2048];
        if (snprintf(lien, sizeof lien, "/proc/self/fd/%.40s", e->d_name) >= (int)sizeof lien) continue;
        const ssize_t n = readlink(lien, cible, sizeof cible - 1);
        if (n <= 14) continue;
        cible[n] = 0;
        if (!strcmp(cible + n - 14, "/instance.lock")) {
            cible[n - 14] = 0;
            snprintf(racine, sizeof racine, "%s/saves", cible);
        }
    }
    closedir(d);
}

/* La plus grande version terminée d'un emplacement ; 0 s'il n'y en a pas. */
static long version_de(const char *dossier) {
    long v = 0;
    DIR *d = opendir(dossier);
    if (!d) return 0;
    const struct dirent *e;
    while ((e = readdir(d))) {
        char *fin, manifeste[4096];
        if (e->d_name[0] != 'v') continue;
        const long n = strtol(e->d_name + 1, &fin, 10);
        if (*fin || n <= v) continue;
        if (snprintf(manifeste, sizeof manifeste, "%s/%s/manifest", dossier, e->d_name) < (int)sizeof manifeste &&
            !access(manifeste, F_OK)) v = n;
    }
    closedir(d);
    return v;
}

static long version_connue(const char *nom) {
    for (int i = 0; i < nombre; i++) if (!strcmp(lus[i].nom, nom)) return lus[i].version;
    return 0;
}

static bool noter_version(const char *nom, long v) {
    int i = 0;
    while (i < nombre && strcmp(lus[i].nom, nom)) i++;
    if (i == nombre) {
        if (nombre == MAX_EMPLACEMENTS) return false;
        memcpy(lus[i].nom, nom, sizeof lus[i].nom);
        lus[i].version = 0;
        nombre++;
    }
    if (v == lus[i].version) return false;
    /* Un numéro plus petit (sauvegarde restaurée ou effacée) n'est pas un enregistrement. */
    const bool nouveau = v > lus[i].version;
    lus[i].version = v;
    return nouveau;
}

/* <racine>/<compte>/<guid>/SARCnnnn~<empreinte>/v<n>/ */
static bool voir_enregistrements(void) {
    bool change = false;
    char p1[3400];
    DIR *a = racine[0] ? opendir(racine) : NULL;
    if (!a) return false;
    const struct dirent *ea, *eb, *ec;
    while ((ea = readdir(a))) {
        strcpy(p1, racine);
        if (!sous_dossier(p1, sizeof p1, ea)) continue;
        DIR *b = opendir(p1);
        if (!b) continue;
        const size_t n1 = strlen(p1);
        while ((eb = readdir(b))) {
            p1[n1] = 0;
            if (!sous_dossier(p1, sizeof p1, eb)) continue;
            DIR *c = opendir(p1);
            if (!c) continue;
            const size_t n2 = strlen(p1);
            while ((ec = readdir(c))) {
                char nom[16] = {0};
                p1[n2] = 0;
                if (strlen(ec->d_name) < 9 || ec->d_name[8] != '~') continue;
                memcpy(nom, ec->d_name, 8);
                if (!nom_valide(nom) || !sous_dossier(p1, sizeof p1, ec)) continue;
                const long v = version_de(p1);
                if (v > 0 && noter_version(nom, v) && deja_lus) {
                    memcpy(ecrit, nom, sizeof ecrit);
                    v_ecrit = v;
                    enregistrements++;
                    change = true;
                }
            }
            closedir(c);
        }
        closedir(b);
    }
    closedir(a);
    deja_lus = true;
    return change;
}

static void ouvrir_journal(void) {
    char p[3072];
    const char *etat = getenv("XDG_STATE_HOME"), *maison = getenv("HOME");
    int n = -1;
    if (etat && etat[0] == '/') n = snprintf(p, sizeof p, "%s/PengVIn/runs/last.log", etat);
    else if (maison && maison[0] == '/') n = snprintf(p, sizeof p, "%s/.local/state/PengVIn/runs/last.log", maison);
    if (n <= 0 || n >= (int)sizeof p) return;
    journal = open(p, O_RDONLY | O_CLOEXEC);
    if (journal >= 0 && (place = lseek(journal, 0, SEEK_END)) < 0) {
        close(journal);
        journal = -1;
    }
}

static bool ligne(const char *s) {
    const char *m = strstr(s, MARQUE);
    char nom[16] = {0};
    if (!m || !strstr(s, "xgamesave")) return false;
    strncpy(nom, m + sizeof MARQUE - 1, 8);
    if (!nom_valide(nom)) return false;
    memcpy(charge, nom, sizeof charge);
    v_charge = version_connue(nom);
    chargements++;
    return true;
}

static bool voir_chargements(void) {
    static char bloc[65536];
    bool change = false;
    if (journal < 0) return false;
    for (int tour = 0; tour < 32; tour++) {
        const ssize_t n = pread(journal, bloc, sizeof bloc, place);
        if (n <= 0) break;
        place += n;
        for (ssize_t i = 0; i < n; i++) {
            if (bloc[i] == '\n') {
                reste[n_reste] = 0;
                change |= ligne(reste);
                n_reste = 0;
            } else if (n_reste < sizeof reste - 1 && bloc[i]) {
                reste[n_reste++] = bloc[i];
            }
        }
        if (n < (ssize_t)sizeof bloc) break;
    }
    return change;
}

static uintptr_t bulle_origine; /* voir « la fiche du rival » */

static void prevenir(void) {
    char json[512];
    const int n = snprintf(json, sizeof json,
        "{\"name\":\"rivals.saves\",\"payload\":{\"log\":%s,\"loads\":%ld,\"slot\":\"%s\",\"version\":%ld,"
        "\"commits\":%ld,\"wslot\":\"%s\",\"wversion\":%ld,\"card\":%s}}",
        journal >= 0 ? "true" : "false", chargements, charge, v_charge, enregistrements, ecrit, v_ecrit,
        bulle_origine ? "true" : "false");
    if (n > 0 && n < (int)sizeof json)
        hote->events.emit(hote->events.ctx, PENGVIN_UTF8_LIT("vise:emit_event"),
                          (pengvin_utf8_t){(const uint8_t *)json, (size_t)n}, 0);
}

/* ---- le nom du rival dans le ciblage ----
 * Le jeu garde pour chaque personnage une fiche « nom à afficher », lue avant « Stranger » et avant le nom du gang. Sa
 * fonction ENTITY::_SET_PROMPT_CHARACTER_HASH_FOR_ENTITY y met une clé de texte. On y met une clé à nous, et quand le
 * jeu demande le texte de cette clé, on répond le nom du rival.
 * Le script dit qui il est par vise.storage :
 * "cible":"<poignée, 32 chiffres><« 0 », ou « 1 » s'il se rend><nom>\n<gang>", le tout en hexadécimal. */
#define POSER_CLE 0xB565357909C05D62ull
#define RVA_PED 0x526E340u
static const uint8_t S_PED[] = {0x56, 0x48, 0x83, 0xEC, 0x20, 0xE8};
typedef void *(__attribute__((ms_abi)) *fn_ped)(const uint64_t *);

/* Tous les textes affichés passent ici : (contexte, clé, jamais nul) -> texte. */
#define RVA_LIBELLE 0xB85CF0u
static const uint8_t S_LIBELLE[] = {0x41, 0x57, 0x41, 0x56, 0x56, 0x57, 0x53, 0x48, 0x83, 0xEC, 0x20};
typedef const char *(__attribute__((ms_abi)) *fn_libelle)(void *, uint32_t, uint64_t);
static uintptr_t libelle_origine;

/* Les noms donnés depuis le lancement. On n'en efface aucun : un ancien rival garde le sien. */
#define MAX_NOMS 256
typedef struct { uint32_t cle; bool vu; char nom[96]; } nom_t;
static nom_t noms[MAX_NOMS];
static int n_noms;               /* publié après l'écriture du nom */

static void *rival;              /* le personnage, recalculé à chaque image ; NULL si aucun */
static bool se_rend;
static uint64_t poignee[2];
static uint32_t cle_rival;
static void *etiquete;           /* le personnage qui porte déjà cle_rival */

static __attribute__((ms_abi)) const char *libelle(void *contexte, uint32_t cle, uint64_t options) {
    const int n = __atomic_load_n(&n_noms, __ATOMIC_ACQUIRE);
    for (int i = 0; i < n; i++) {
        if (noms[i].cle != cle) continue;
        if (!__atomic_exchange_n(&noms[i].vu, true, __ATOMIC_RELAXED)) LOG(hote, PENGVIN_LOG_INFO, "nom du rival affiché par le jeu");
        return noms[i].nom;
    }
    const char *t = ((fn_libelle)__atomic_load_n(&libelle_origine, __ATOMIC_ACQUIRE))(contexte, cle, options);
    if (!t || !__atomic_load_n(&se_rend, __ATOMIC_ACQUIRE) || !__atomic_load_n(&rival, __ATOMIC_ACQUIRE) ||
        (t[0] | 32) != 'g' || strcasecmp(t, "Greet")) return t;
    const bool capitales = t[1] >= 'A' && t[1] <= 'Z';
    return capitales ? "SPARE" : "Spare";
}

static bool est(uint32_t rva, const uint8_t *code, size_t n) {
    uint8_t lu[32];
    return n <= sizeof lu && hote->memory.read(hote->title_base + rva, lu, n) && !memcmp(lu, code, n);
}

static void poser_nom(void) {
    if (!hote->hooks.install_detour || !hote->natives.invoke || !est(RVA_PED, S_PED, sizeof S_PED) ||
        !est(RVA_LIBELLE, S_LIBELLE, sizeof S_LIBELLE)) {
        LOG(hote, PENGVIN_LOG_WARN, "nom du rival : version du jeu inconnue, « Stranger » reste affiché");
        return;
    }
    if (!hote->hooks.install_detour(hote->hooks.ctx, hote->title_base + RVA_LIBELLE, S_LIBELLE, sizeof S_LIBELLE,
                                    (uintptr_t)libelle, &libelle_origine) || !libelle_origine) {
        libelle_origine = 0;
        LOG(hote, PENGVIN_LOG_WARN, "nom du rival : crochet refusé, « Stranger » reste affiché");
        return;
    }
    LOG(hote, PENGVIN_LOG_INFO, "nom du rival : prêt");
}

/* La clé de ce nom, ajouté à la liste s'il est nouveau ; 0 si la liste est pleine. */
static uint32_t cle_de(const uint8_t *nom, size_t n) {
    uint32_t c = 2166136261u;
    for (size_t i = 0; i < n; i++) c = (c ^ nom[i]) * 16777619u;
    c = c ? c : 1;
    for (int i = 0; i < n_noms; i++) if (noms[i].cle == c) return c;
    if (n_noms == MAX_NOMS) return 0;
    memcpy(noms[n_noms].nom, nom, n);
    noms[n_noms].nom[n] = 0;
    noms[n_noms].cle = c;
    __atomic_store_n(&n_noms, n_noms + 1, __ATOMIC_RELEASE);
    return c;
}

/* ---- la fiche du rival dans la bulle de la carte ----
 * Le nom d'une icône sert au menu latéral et à la bulle au survol. La bulle est remplie par une fonction à part :
 * (curseur, texte ou nul, clé). Quand le texte est le nom d'un de nos rivaux, on lui donne la fiche à la place ; le menu
 * garde le nom. Le jeu copie le texte avant de rendre la main.
 * Le script donne les fiches par vise.storage : "bulles":"<nom, 0x1F, fiche, 0x1E, …>", en hexadécimal. */
#define RVA_BULLE 0x23259A0u
static const uint8_t S_BULLE[] = {0x56, 0x57, 0x48, 0x83, 0xEC, 0x28, 0x48, 0x89, 0xCE, 0x48, 0x89, 0xD1, 0x44, 0x89, 0xC2};
#define RVA_TEXTE 0x232B930u /* (texte ou nul, clé) -> texte */
static const uint8_t S_TEXTE[] = {0x48, 0x85, 0xC9, 0x74, 0x04, 0x48, 0x89, 0xC8, 0xC3, 0x85, 0xD2};
typedef uint64_t (__attribute__((ms_abi)) *fn_bulle)(void *, const char *, uint32_t);
typedef const char *(__attribute__((ms_abi)) *fn_texte)(const char *, uint32_t);

#define MAX_FICHES 10
typedef struct { int n; struct { char nom[96], texte[400]; } f[MAX_FICHES]; } fiches_t;
/* Une liste publiée n'est jamais modifiée ni libérée : le jeu peut être en train de la lire. Elle change rarement. */
static fiches_t *fiches;
static bool bulle_vue;

static __attribute__((ms_abi)) uint64_t bulle(void *curseur, const char *texte, uint32_t cle) {
    const fiches_t *l = __atomic_load_n(&fiches, __ATOMIC_ACQUIRE);
    if (l && l->n) {
        const char *t = ((fn_texte)(hote->title_base + RVA_TEXTE))(texte, cle);
        for (int i = 0; t && i < l->n; i++) {
            if (strcmp(t, l->f[i].nom)) continue;
            if (!__atomic_exchange_n(&bulle_vue, true, __ATOMIC_RELAXED)) LOG(hote, PENGVIN_LOG_INFO, "fiche du rival affichée sur la carte");
            texte = l->f[i].texte;
            break;
        }
    }
    return ((fn_bulle)__atomic_load_n(&bulle_origine, __ATOMIC_ACQUIRE))(curseur, texte, cle);
}

static void poser_bulle(void) {
    if (!hote->hooks.install_detour || !est(RVA_BULLE, S_BULLE, sizeof S_BULLE) || !est(RVA_TEXTE, S_TEXTE, sizeof S_TEXTE) ||
        !hote->hooks.install_detour(hote->hooks.ctx, hote->title_base + RVA_BULLE, S_BULLE, sizeof S_BULLE,
                                    (uintptr_t)bulle, &bulle_origine) || !bulle_origine) {
        bulle_origine = 0;
        LOG(hote, PENGVIN_LOG_WARN, "fiche sur la carte indisponible : le nom reste sur une ligne");
        return;
    }
    LOG(hote, PENGVIN_LOG_INFO, "fiche sur la carte : prête");
}

static char donnees[4300];
static struct timespec vu;
static bool vu_une_fois;

static int chiffre(char c) {
    return c >= '0' && c <= '9' ? c - '0' : c >= 'a' && c <= 'f' ? c - 'a' + 10 : -1;
}

static int octet(const char *p) {
    const int a = chiffre(p[0]);
    const int b = a < 0 ? -1 : chiffre(p[1]);
    return b < 0 ? -1 : a << 4 | b;
}

static void lire_bulles(const char *f) {
    static fiches_t neuf;
    const char *p = strstr(f, "\"bulles\":\"");
    if (!p || !bulle_origine) return;
    memset(&neuf, 0, sizeof neuf);
    int c;
    size_t k = 0;
    bool texte = false;
    for (p += 10; neuf.n < MAX_FICHES && (c = octet(p)) >= 0; p += 2) {
        if (c == 0x1F) {
            texte = true;
            k = 0;
        } else if (c == 0x1E) {
            neuf.n++;
            texte = false;
            k = 0;
        } else if (texte ? k < sizeof neuf.f[0].texte - 1 : k < sizeof neuf.f[0].nom - 1) {
            if (texte) neuf.f[neuf.n].texte[k++] = (char)c;
            else neuf.f[neuf.n].nom[k++] = (char)c;
        }
    }
    if (neuf.n < MAX_FICHES) memset(&neuf.f[neuf.n], 0, sizeof neuf.f[0]); /* la dernière, si elle est incomplète */
    const fiches_t *l = fiches;
    if (l && !memcmp(l, &neuf, sizeof neuf)) return;
    fiches_t *copie = malloc(sizeof *copie);
    if (!copie) return;
    *copie = neuf;
    __atomic_store_n(&fiches, copie, __ATOMIC_RELEASE);
}

static void lire_cible(void) {
    struct stat st;
    if ((!libelle_origine && !bulle_origine) || !donnees[0] || stat(donnees, &st)) return;
    if (st.st_mtim.tv_sec == vu.tv_sec && st.st_mtim.tv_nsec == vu.tv_nsec) return;
    vu = st.st_mtim;
    static char f[131072];
    const int d = open(donnees, O_RDONLY | O_CLOEXEC);
    if (d < 0) return;
    const ssize_t n = read(d, f, sizeof f - 1);
    close(d);
    if (n <= 0) return;
    f[n] = 0;
    lire_bulles(f);
    if (!vu_une_fois) { /* cible écrite avant ce lancement : ce personnage n'existe plus */
        vu_une_fois = true;
        return;
    }
    const char *p = strstr(f, "\"cible\":\"");
    if (!p || !libelle_origine) return;
    p += 9;
    uint8_t o[17 + 95 + 48];
    size_t k = 0;
    while (k < sizeof o && chiffre(p[0]) >= 0 && chiffre(p[1]) >= 0) {
        o[k++] = (uint8_t)(chiffre(p[0]) << 4 | chiffre(p[1]));
        p += 2;
    }
    if (*p != '"' || k <= 17) return;
    __atomic_store_n(&se_rend, o[16] == '1', __ATOMIC_RELEASE);
    const uint8_t *nom = o + 17, *coupe = memchr(nom, '\n', k - 17);
    const size_t n_nom = coupe ? (size_t)(coupe - nom) : k - 17;
    if (!n_nom || n_nom >= sizeof noms[0].nom) return;
    const uint32_t cle = cle_de(nom, n_nom);
    if (cle == cle_rival && !memcmp(o, poignee, 16)) return;
    memcpy(poignee, o, 16);
    cle_rival = cle;
    etiquete = NULL;
    LOG(hote, PENGVIN_LOG_INFO, "nom du rival reçu");
}

static void suivre_rival(void) {
    void *p = NULL;
    if (libelle_origine && poignee[0]) {
        _Alignas(16) uint64_t h[2] = {poignee[0], poignee[1]};
        p = ((fn_ped)(hote->title_base + RVA_PED))(h);
    }
    __atomic_store_n(&rival, p, __ATOMIC_RELEASE);
    if (p && p != etiquete && cle_rival) {
        const uint64_t args[3] = {poignee[0], poignee[1], cle_rival};
        uint64_t r[4] = {0};
        etiquete = p; /* un seul essai par personnage et par nom */
        if (hote->natives.invoke(POSER_CLE, args, 3, r, 4)) LOG(hote, PENGVIN_LOG_INFO, "nom du rival posé sur lui");
        else LOG(hote, PENGVIN_LOG_WARN, "nom du rival : le jeu a refusé l'étiquette");
    }
}

static void tick(uintptr_t user, uint32_t frame, double dt, bool joueur_pret) {
    (void)user; (void)frame;
    if (joueur_pret) suivre_rival();
    else __atomic_store_n(&rival, NULL, __ATOMIC_RELEASE);
    attente += dt;
    battement += dt;
    if (attente < 0.5) return;
    attente = 0;
    lire_cible();
    if (!racine[0]) trouver_racine();
    const bool e = voir_enregistrements(), c = voir_chargements();
    if (e || c || battement >= 5) {
        battement = 0;
        prevenir();
    }
}

static void arret(uintptr_t user) {
    (void)user;
    __atomic_store_n(&rival, NULL, __ATOMIC_RELEASE);
    poignee[0] = 0;
    if (libelle_origine) hote->hooks.remove_detour(hote->hooks.ctx, hote->title_base + RVA_LIBELLE);
    if (bulle_origine) hote->hooks.remove_detour(hote->hooks.ctx, hote->title_base + RVA_BULLE);
    if (journal >= 0) close(journal);
    journal = -1;
}

__attribute__((visibility("default")))
bool pengvin_mod_entry(const pengvin_host_api_t *h, pengvin_mod_callbacks_t *cb) {
    if (!h || !cb || h->abi_version != PENGVIN_MOD_ABI_VERSION ||
        h->size < offsetof(pengvin_host_api_t, actions_ext)) {
        return false;
    }
    /* Le chemin est placé tel quel dans du JSON : on refuse ce qu'il faudrait échapper. */
    for (size_t i = 0; i < h->mod_dir.len; i++) {
        const uint8_t c = h->mod_dir.data[i];
        if (c < 0x20 || c == '"' || c == '\\') {
            LOG(h, PENGVIN_LOG_ERROR, "chemin du mod non pris en charge");
            return false;
        }
    }
    char json[4096];
    const int n = h->mod_dir.len == 0 || h->mod_dir.len > 4000 ? -1
        : snprintf(json, sizeof json, "{\"dir\":\"%.*s/scripts\"}", (int)h->mod_dir.len,
                   (const char *)h->mod_dir.data);
    if (n <= 0 || (size_t)n >= sizeof json) {
        LOG(h, PENGVIN_LOG_ERROR, "chemin du mod vide ou trop long");
        return false;
    }
    hote = h;
    ouvrir_journal();
    if (journal < 0) LOG(h, PENGVIN_LOG_WARN, "journal de partie introuvable : la sauvegarde chargée sera devinée");
    if (!h->events.emit(h->events.ctx, PENGVIN_UTF8_LIT("vise:register_scripts"),
                        (pengvin_utf8_t){(const uint8_t *)json, (size_t)n}, 0)) {
        LOG(h, PENGVIN_LOG_ERROR, "VISE n'a pas pu être prévenu : scripts non chargés");
        arret(0);
        return false;
    }
    snprintf(donnees, sizeof donnees, "%.*s/../.pengvin/data/vise/scripts/.data/rivals.json", (int)h->mod_dir.len,
             (const char *)h->mod_dir.data);
    poser_nom();
    poser_bulle();
    cb->tick = tick;
    cb->shutdown = arret;
    LOG(h, PENGVIN_LOG_INFO, "scripts confiés à VISE, sauvegardes suivies");
    return true;
}
