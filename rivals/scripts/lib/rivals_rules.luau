--!strict
-- Règles des rivaux : naissance, évolution, retour, trêve, profil criminel. Aucun appel au jeu ici : tout se teste
-- hors du jeu. Règles et surnoms repris et allégés de Perpetuity 0.5.12 (https://github.com/wShimp/Perpetuity,
-- licence MIT, (c) 2026 wShimp and Perpetuity contributors ; voir LICENSE-Perpetuity.txt).

local Data = require("rivals_data")

local Noms = require("rivals_noms")
local Rules = {}

Rules.MAX_RIVAUX = 5 -- ennemis ; ceux qui sont en paix ne comptent pas
Rules.MAX_PAIX = 5 -- rivaux en paix gardés en mémoire
Rules.MAX_SURVIVANTS = 8
Rules.RANG_MAX = 3
Rules.RECENTS = 60 -- mots (prénoms, familles, surnoms) à ne pas resservir tout de suite
Rules.ENTRE_NAISSANCES = 300 -- s de jeu entre deux nouveaux rivaux (sauf s'il vous a battu)
Rules.RETOUR_MIN, Rules.RETOUR_MAX = 900, 1800 -- s de jeu avant qu'il revienne
Rules.ENTRE_RETOURS = 1800 -- s de jeu entre deux attaques, au moins
Rules.TERRITOIRE = 400 -- m autour d'un repaire de son gang : c'est là qu'il vous attaque
Rules.TRAQUE = 5400 -- s de jeu : hors de son territoire, une attaque au plus toutes les 1 h 30
Rules.VISITE = 120 -- s de jeu après une rencontre avant qu'il soit de nouveau chez lui
Rules.PROMOTION = 2400 -- s de jeu sans le croiser : il prend la tête de son repaire
-- Profil criminel du jeu : note de -100 à +10, un palier tous les 30 points environ.
-- Événements de la table du jeu (montants relevés en 1.0.2.1) ; `secours` : écart si le jeu refuse l'événement.
Rules.PROFIL = {
    epargne = { ev = 0xA71CA9C5, secours = 2 }, humilier = { ev = 0x22B0C2E6, secours = -1 },
    achever = { ev = 0x483D975D, secours = -2 }, trahir = { ev = 0x576FE903, secours = -5 },
}


export type Personne = {
    uid: number, nom: string, gang: string, modele: string, caractere: string,
    rang: number, -- 0 : simple survivant ; 1 à 3 : rival
    fuites: number, victoires: number, rancune: number, epargnes: number,
    surnom: string?, motif: string?, origine: string?, -- origine : comment il est devenu un rival
    repaire: string?, paix: boolean?,
    zone: string?, tenue: string?, -- repaire le plus proche de votre rencontre ; apparence (voir rivals_tenue)
    forces: { string }, faiblesse: string?, -- ce qui le rend dangereux, et ce qui le perd (voir Rules.FORCES)
    connus: { string }, -- forces et faiblesse que vous avez constatées en l'affrontant : ce que dit sa fiche
    vu: number, retour: number, -- heures (s de jeu cumulées)
    secret: boolean?, -- nouveau rival dont vous ne savez encore rien : ni annonce, ni carte, jusqu'à son premier texto
}
export type Etat = {
    partie: string?, -- à quelle histoire appartiennent ces rivaux (nil : celle d'avant le 24/12/2026)
    v: number, t: number, serie: number, naissance: number, embuscade: number, gens: { Personne },
    armes: { { id: string, objet: number, nom: string } }, -- armes de rivaux tués, que vous avez ramassées
    recents: { string }, -- prénoms, familles et surnoms déjà servis dernièrement
}

local CARACTERES = { "Cautious", "Hotheaded", "Resourceful", "Loyal", "Bold" }

-- modèle (majuscules) -> gang, et liste des modèles de femmes
local GANG_DE: { [string]: string } = {}
local FEMME: { [string]: boolean } = {}
for cle, g in pairs(Data.GANGS :: any) do
    for _, m in g.hommes do
        GANG_DE[string.upper(m)] = cle
    end
    for _, m in g.femmes do
        GANG_DE[string.upper(m)] = cle
        FEMME[string.upper(m)] = true
    end
end

function Rules.gang_de(modele: string): string?
    return GANG_DE[string.upper(modele)]
end

function Rules.nom_gang(cle: string): string
    return (Data.GANGS :: any)[cle].nom
end

-- Entier dans [1, n] ; remplaçable par les essais.
Rules.tirer = function(n: number): number
    return math.random(1, n)
end

-- Forces et faiblesses. Une force ne va jamais avec la faiblesse contraire.
Rules.FORCES = {
    precis = { contre = "myope", fiche = "Dead Shot" },
    solide = { contre = "fragile", fiche = "Tough" },
    brutal = { fiche = "Heavy Hitter" },
    rapide = { contre = "lent", fiche = "Fast" },
    tenace = { contre = "lache", fiche = "Relentless" },
} :: { [string]: { contre: string?, fiche: string } }
Rules.FAIBLESSES = {
    myope = "Poor Eyesight", fragile = "Fragile", lent = "Slow", lache = "Coward",
} :: { [string]: string }
Rules.MAX_FORCES = 3
local LISTE_FORCES = { "precis", "solide", "brutal", "rapide", "tenace" }
local LISTE_FAIBLESSES = { "myope", "fragile", "lent", "lache" }
-- Ce qui contredirait son caractère.
local JAMAIS: { [string]: string } = { Cautious = "tenace", Hotheaded = "lache", Bold = "lache" }

-- Une force et une faiblesse, tirées une fois pour toutes. Remplaçable par les essais.
Rules.traits_neufs = function(caractere: string): ({ string }, string?)
    local force, faiblesse = "", ""
    repeat
        force = LISTE_FORCES[Rules.tirer(#LISTE_FORCES)]
    until force ~= JAMAIS[caractere]
    local n = Rules.tirer(#LISTE_FAIBLESSES)
    repeat
        faiblesse = LISTE_FAIBLESSES[n]
        n = n % #LISTE_FAIBLESSES + 1
    until faiblesse ~= JAMAIS[caractere] and faiblesse ~= Rules.FORCES[force].contre
    return { force }, faiblesse
end

function Rules.a_force(p: Personne, f: string): boolean
    return table.find(p.forces, f) ~= nil
end

-- Il s'en est sorti et a appris : une force de plus. Si elle contredit sa faiblesse, il l'a surmontée.
local function apprendre(p: Personne): string?
    local libres = {}
    for _, f in LISTE_FORCES do
        if not Rules.a_force(p, f) and f ~= JAMAIS[p.caractere] then
            table.insert(libres, f)
        end
    end
    if #p.forces >= Rules.MAX_FORCES or #libres == 0 or Rules.tirer(2) ~= 1 then
        return nil
    end
    local f = libres[Rules.tirer(#libres)]
    table.insert(p.forces, f)
    if Rules.FORCES[f].contre == p.faiblesse then
        p.faiblesse = nil
    end
    return f
end

function Rules.tous_traits(forces: { string }, faiblesse: string?): { string }
    local l = table.clone(forces)
    if faiblesse ~= nil then
        table.insert(l, faiblesse)
    end
    return l
end

-- Vous l'avez affronté : vous savez maintenant ce qu'il vaut.
local function constater(p: Personne)
    p.connus = Rules.tous_traits(p.forces, p.faiblesse)
end

-- Son nom sur la carte, sur une seule ligne : ce texte sert aussi au menu latéral, où plusieurs lignes débordent.
-- SURVOL : src/rivals.c sait mettre la fiche complète (Rules.bulle) dans la bulle au survol ; le nom suffit alors.
-- Sinon, tout tient sur cette ligne. LISTE : une ligne par information (« ~n~ » est le retour à la ligne du jeu).
Rules.SURVOL = false
-- Seulement ce que vous avez constaté : une force gagnée depuis n'y est pas encore.
Rules.LISTE = false
local function constats(p: Personne): (string, string?, boolean)
    local forces, faible = {}, nil
    for _, c in p.connus do
        if Rules.FORCES[c] ~= nil then
            table.insert(forces, Rules.FORCES[c].fiche)
        else
            faible = Rules.FAIBLESSES[c]
        end
    end
    local inconnu = #p.connus == 0
    return if inconnu then "???" elseif #forces > 0 then table.concat(forces, ", ") else "None", faible, inconnu
end

function Rules.fiche(p: Personne): string
    if Rules.SURVOL then
        return Rules.affiche(p)
    end
    local f, faible, inconnu = constats(p)
    local gang = Rules.nom_gang(p.gang)
    if Rules.LISTE then
        return table.concat({ Rules.affiche(p), "Gang: " .. gang, "Level: " .. p.rang, "Skills: " .. f,
            "Weakness: " .. (if inconnu then "???" else faible or "None") }, "~n~")
    end
    return table.concat({ Rules.affiche(p), "LVL " .. p.rang, if inconnu then "Skills: ???" else "+ " .. f }, " | ")
        .. (if faible then " | - " .. faible else "")
end

function Rules.neuf(): Etat
    return { v = 1, t = 0, serie = 0, naissance = -1e6, embuscade = -1e6, gens = {}, recents = {}, armes = {} }
end

-- Un surnom gardé d'une ancienne version, sans rapport avec son caractère, est remplacé.
local function surnom_connu(p: any, uid: number): string?
    if type(p.surnom) ~= "string" then
        return nil
    end
    local l = Noms[p.gang].surnoms[p.caractere]
    return if table.find(l, p.surnom) ~= nil then p.surnom else l[uid % #l + 1]
end

-- Relit un état enregistré ; tout ce qui est abîmé est écarté.
function Rules.relire(brut: any): Etat
    local e = Rules.neuf()
    if type(brut) ~= "table" or brut.v ~= 1 then
        return e
    end
    local function nombre(v: any, defaut: number): number
        return if type(v) == "number" and v == v and math.abs(v) < 1e12 then v else defaut
    end
    e.t = nombre(brut.t, 0)
    e.serie = nombre(brut.serie, 0)
    e.partie = if type(brut.partie) == "string" and #brut.partie < 40 then brut.partie else nil
    e.naissance = nombre(brut.naissance, -1e6)
    e.embuscade = nombre(brut.embuscade, -1e6)
    for _, n in (if type(brut.recents) == "table" then brut.recents else {}) do
        if type(n) == "string" and #n < 40 and #e.recents < Rules.RECENTS then
            table.insert(e.recents, n)
        end
    end
    for _, a in (if type(brut.armes) == "table" then brut.armes else {}) do
        if type(a) == "table" and type(a.id) == "string" and string.match(a.id, "^%x+$") and #a.id == 32 and #e.armes < 12
            and type(a.objet) == "number" and Rules.ARMES[a.objet] ~= nil and type(a.nom) == "string" and #a.nom < 80 then
            table.insert(e.armes, { id = a.id, objet = a.objet, nom = a.nom })
        end
    end
    for _, p in (if type(brut.gens) == "table" then brut.gens else {}) do
        if type(p) == "table" and type(p.nom) == "string" and type(p.modele) == "string"
            and GANG_DE[string.upper(p.modele)] == p.gang and table.find(CARACTERES, p.caractere) ~= nil
            and #e.gens < Rules.MAX_RIVAUX + Rules.MAX_PAIX + Rules.MAX_SURVIVANTS then
            local uid = nombre(p.uid, 0)
            -- Un rival d'avant les traits reçoit les siens ; ils sont gardés à l'enregistrement suivant.
            local forces: { string }, faiblesse: string? = {}, nil
            if type(p.forces) == "table" then
                for _, f in p.forces do
                    if type(f) == "string" and Rules.FORCES[f] ~= nil and table.find(forces, f) == nil
                        and #forces < Rules.MAX_FORCES then
                        table.insert(forces, f)
                    end
                end
                if type(p.faiblesse) == "string" and Rules.FAIBLESSES[p.faiblesse] ~= nil then
                    faiblesse = p.faiblesse
                end
            else
                forces, faiblesse = Rules.traits_neufs(p.caractere)
            end
            -- Un rival d'avant la fiche : ses traits vous avaient déjà été dits.
            local connus: { string } = {}
            if type(p.connus) == "table" then
                for _, c in p.connus do
                    if type(c) == "string" and (Rules.FORCES[c] ~= nil or Rules.FAIBLESSES[c] ~= nil)
                        and table.find(connus, c) == nil then
                        table.insert(connus, c)
                    end
                end
            elseif nombre(p.rang, 0) > 0 then
                connus = Rules.tous_traits(forces, faiblesse)
            end
            e.serie = math.max(e.serie, uid)
            table.insert(e.gens, {
                uid = uid, nom = p.nom, gang = p.gang, modele = p.modele, caractere = p.caractere,
                rang = math.clamp(math.floor(nombre(p.rang, 0)), 0, Rules.RANG_MAX),
                fuites = nombre(p.fuites, 0), victoires = nombre(p.victoires, 0),
                rancune = math.clamp(nombre(p.rancune, 0), 0, 5), epargnes = nombre(p.epargnes, 0),
                surnom = if p.origine == "club" and type(p.surnom) == "string" then p.surnom else surnom_connu(p, uid), forces = forces, faiblesse = faiblesse, connus = connus,
                origine = if type(p.origine) == "string" then p.origine else nil,
                motif = if type(p.motif) == "string" then p.motif else nil,
                repaire = if type(p.repaire) == "string" then p.repaire else nil,
                paix = if p.paix == true then true else nil,
                secret = if p.secret == true then true else nil,
                zone = if type(p.zone) == "string" then p.zone else nil,
                tenue = if type(p.tenue) == "string" and string.match(p.tenue, "^[%x:,]+$") then p.tenue else nil,
                vu = nombre(p.vu, e.t), retour = nombre(p.retour, e.t + Rules.RETOUR_MIN),
            })
        end
    end
    return e
end

function Rules.rivaux(e: Etat): { Personne }
    local r: { Personne } = {}
    for _, p in e.gens do
        if p.rang > 0 then
            table.insert(r, p)
        end
    end
    return r
end

-- « Marco "Fuse" Rivera »
function Rules.affiche(p: Personne): string
    if p.surnom == nil then
        return p.nom
    end
    local prenom, reste = string.match(p.nom, "^(%S+)(.*)$")
    return string.format('%s "%s"%s', prenom or p.nom, p.surnom :: string, reste or "")
end

-- Le surnom seul, une fois que vous le connaissez.
function Rules.court(p: Personne): string
    return p.surnom or p.nom
end

-- Mots déjà portés par quelqu'un, ou servis dernièrement.
local function deja_pris(e: Etat): { [string]: boolean }
    local r: { [string]: boolean } = {}
    for _, n in e.recents do
        r[n] = true
    end
    for _, p in e.gens do
        local prenom, famille = string.match(p.nom, "^(%S+)%s+(.+)$")
        r[prenom or p.nom] = true
        r[famille or p.nom] = true
        if p.surnom ~= nil then
            r[p.surnom] = true
        end
    end
    return r
end

local function retenir(e: Etat, mot: string)
    table.insert(e.recents, mot)
    while #e.recents > Rules.RECENTS do
        table.remove(e.recents, 1)
    end
end

-- Un mot au hasard dans une ou deux listes, neuf si possible.
local function piocher(pris: { [string]: boolean }, a: { string }, b: { string }): string
    local mot = ""
    for _ = 1, 40 do
        local i = Rules.tirer(#a + #b)
        mot = if i <= #a then a[i] else b[i - #a]
        if not pris[mot] then
            break
        end
    end
    return mot
end

-- Son caractère, tiré une fois pour toutes ; vos choix peuvent le changer. Remplaçable par les essais.
Rules.caractere_neuf = function(): string
    return CARACTERES[Rules.tirer(#CARACTERES)]
end

function Rules.inconnu(e: Etat, modele: string): Personne?
    local cle = Rules.gang_de(modele)
    if cle == nil then
        return nil
    end
    local g, plus = (Data.GANGS :: any)[cle], Noms[cle]
    local femme = FEMME[string.upper(modele)] == true
    local pris = deja_pris(e)
    local prenom = piocher(pris, if femme then plus.femmes else plus.hommes, if femme then {} else g.prenoms)
    pris[prenom] = true
    local famille = piocher(pris, plus.familles, g.familles)
    retenir(e, prenom)
    retenir(e, famille)
    local nom = prenom .. " " .. famille
    e.serie += 1
    local caractere = Rules.caractere_neuf()
    local forces, faiblesse = Rules.traits_neufs(caractere)
    return {
        uid = e.serie, nom = nom, gang = cle, modele = modele, caractere = caractere,
        forces = forces, faiblesse = faiblesse, connus = {},
        rang = 0, fuites = 0, victoires = 0, rancune = 0, epargnes = 0, vu = e.t, retour = e.t,
    }
end

-- Un surnom de son gang qui dit son caractère. Une fois surnommé, il ne change plus de caractère.
local function baptiser(e: Etat, p: Personne)
    if p.surnom ~= nil then
        return
    end
    p.surnom = piocher(deja_pris(e), Noms[p.gang].surnoms[p.caractere], {})
    retenir(e, p.surnom :: string)
end

local function devenir(p: Personne, caractere: string)
    if p.surnom == nil then
        p.caractere = caractere
    end
end

local function valeur(p: Personne): number
    return p.rang * 10 + p.rancune + p.victoires * 3 - (if p.paix then 8 else 0)
end

function Rules.oublier(e: Etat, p: Personne)
    local i = table.find(e.gens, p)
    if i ~= nil then
        table.remove(e.gens, i)
    end
end

-- Les rivaux qui vous en veulent encore.
function Rules.ennemis(e: Etat): { Personne }
    local r: { Personne } = {}
    for _, p in e.gens do
        if p.rang > 0 and not p.paix then
            table.insert(r, p)
        end
    end
    return r
end

-- Laisse tomber les moins marquants si c'est plein, mais jamais `p`.
local function elaguer(e: Etat, p: Personne?)
    local function limiter(max: number, rival: boolean, paix: boolean)
        while true do
            local n = 0
            local faible: Personne? = nil
            for _, q in e.gens do
                if (q.rang > 0) == rival and (not rival or (q.paix == true) == paix) then
                    n += 1
                    if q ~= p then
                        local f = faible
                        if f == nil or valeur(q) < valeur(f) or (valeur(q) == valeur(f) and q.vu < f.vu) then
                            faible = q
                        end
                    end
                end
            end
            if n <= max or faible == nil then
                return
            end
            Rules.oublier(e, faible)
        end
    end
    limiter(Rules.MAX_RIVAUX, true, false)
    limiter(Rules.MAX_PAIX, true, true)
    limiter(Rules.MAX_SURVIVANTS, false, false)
end

-- Fait entrer la personne dans la mémoire.
local function ranger(e: Etat, p: Personne)
    if table.find(e.gens, p) == nil then
        table.insert(e.gens, p)
    end
    elaguer(e, p)
end

-- Les rivaux d'une partie qu'on charge, plus ceux connus juste avant : personne ne se perd. À nom égal, l'histoire la plus
-- récente compte. Les durées sont recalées sur l'horloge de la partie chargée.
function Rules.reunir(e: Etat, courant: Etat): Etat
    local decalage = e.t - courant.t
    e.serie = math.max(e.serie, courant.serie)
    if #e.recents < #courant.recents then
        e.recents = table.clone(courant.recents)
    end
    for _, q in courant.gens do
        local p = table.clone(q)
        p.forces = table.clone(q.forces)
        p.connus = table.clone(q.connus)
        p.vu += decalage
        p.retour += decalage
        local place = #e.gens + 1
        for i, d in e.gens do
            if d.nom == p.nom and d.gang == p.gang then
                place = i
            end
        end
        e.gens[place] = p
    end
    elaguer(e, nil)
    return e
end

-- Change dès que la liste mérite d'être gardée de nouveau.
function Rules.empreinte(e: Etat): string
    local l = { e.partie or "" }
    for _, p in e.gens do
        table.insert(l, table.concat({ p.nom, p.rang, p.fuites, p.victoires, p.epargnes, p.rancune, p.caractere,
            table.concat(p.forces, "+"), p.faiblesse or "", table.concat(p.connus, "+"), tostring(p.paix), tostring(p.secret), p.motif or "", p.repaire or p.zone or "", if p.tenue then "t" else "",
            math.floor(p.retour) }, ","))
    end
    for _, a in e.armes do
        table.insert(l, a.id)
    end
    return table.concat(l, ";")
end

local function programmer(e: Etat, p: Personne)
    p.vu = e.t
    p.retour = e.t + Rules.RETOUR_MIN + Rules.tirer(Rules.RETOUR_MAX - Rules.RETOUR_MIN)
end

local function monter(e: Etat, p: Personne, gagne: boolean): string
    if p.rang > 0 then
        local avant = p.rang
        p.rang = math.min(Rules.RANG_MAX, p.rang + 1)
        return if p.rang > avant then "rang" else "rival"
    end
    p.rang = 1
    p.secret = true
    p.origine = if p.motif == "loss" or p.motif == "broken" then p.motif elseif gagne then "beat"
        elseif p.fuites >= 2 then "escaped" else "fight"
    e.naissance = e.t
    baptiser(e, p)
    return "naissance"
end

-- Vous l'avez battu au fight club. Rend le rival, ou nil : pas d'un gang, déjà connu, trop de rivaux, ou un autre vient de naître.
Rules.CLUB = 3 -- une victoire sur trois contre un membre de gang
-- `annonce` : le nom donné par le club (« Vee "Mad Dog" Watts »), qu'il garde dans la rue.
function Rules.club(e: Etat, p: Personne, sur: boolean, annonce: string?): boolean
    if p.rang > 0 or not sur and e.t - e.naissance < Rules.ENTRE_NAISSANCES or #Rules.ennemis(e) >= Rules.MAX_RIVAUX
        or not sur and Rules.tirer(Rules.CLUB) > 1 then
        return false
    end
    local prenoms, surnom, famille = string.match(annonce or "", '^([^"]+) "([^"]+)" ([^"]+)$')
    if prenoms ~= nil and p.surnom == nil then
        p.nom, p.surnom = string.gsub(prenoms, " ", "-") .. " " .. famille, surnom
    end
    p.rancune = math.min(5, p.rancune + 1)
    monter(e, p, false)
    p.origine, p.motif = "club", nil
    programmer(e, p)
    ranger(e, p)
    return true
end

-- La rencontre n'a rien donné (vous êtes parti, une mission a commencé…) : il réessaiera.
Rules.reporter = programmer

-- Il vous a mis à terre.
function Rules.gagne(e: Etat, p: Personne): string
    p.victoires += 1
    constater(p)
    p.rancune = math.min(5, p.rancune + 1)
    p.paix = nil
    local r = monter(e, p, true)
    programmer(e, p)
    ranger(e, p)
    return r
end

-- Il a survécu à un combat contre vous. `blesse` : vous l'avez touché ; `mordu` : il vous a touché aussi.
-- Rend "naissance", "rang", "rival", "survivant" ou nil (rien à retenir) ; puis la force gagnée, s'il en gagne une.
function Rules.survit(e: Etat, p: Personne, blesse: boolean, mordu: boolean): (string?, string?)
    if p.paix then
        programmer(e, p)
        return nil
    end
    if not blesse and p.rang == 0 then
        return nil -- une simple altercation ne laisse pas de trace
    end
    p.fuites += 1
    if blesse or mordu then
        constater(p) -- avant d'apprendre : la force gagnée ce jour-là restera une surprise
    end
    p.rancune = math.min(5, p.rancune + 1)
    programmer(e, p)
    if p.rang == 0 then
        local raison = p.fuites >= 2 or (blesse and mordu)
        if not raison or e.t - e.naissance < Rules.ENTRE_NAISSANCES or #Rules.ennemis(e) >= Rules.MAX_RIVAUX then
            ranger(e, p)
            return "survivant"
        end
        if p.fuites < 2 then
            p.motif = "fight"
        end
    end
    local appris = if p.rang > 0 then apprendre(p) else nil
    local r = monter(e, p, false)
    if p.motif == nil or p.motif == "fight" then
        if p.fuites >= 3 then
            devenir(p, "Resourceful")
        end
    end
    ranger(e, p)
    return r, appris
end

-- Vous l'avez épargné à terre. Rend "paix" ou "epargne".
function Rules.epargner(e: Etat, p: Personne): string
    p.epargnes += 1
    constater(p)
    p.rancune = math.max(0, p.rancune - 2)
    programmer(e, p)
    p.retour += Rules.RETOUR_MIN
    local paix = p.rancune == 0 or p.epargnes >= 2
    if paix then
        p.paix = true
        p.motif = nil
        devenir(p, "Loyal")
    end
    ranger(e, p)
    return if paix then "paix" else "epargne"
end

-- Vous l'avez encore frappé après sa reddition : il repart vivant, avec une rancune de plus.
function Rules.humilier(e: Etat, p: Personne)
    p.rancune = math.min(5, p.rancune + 2)
    constater(p)
    p.epargnes = 0
    p.paix = nil
    p.motif = "shame"
    devenir(p, "Hotheaded")
    programmer(e, p)
    ranger(e, p)
end

-- Il est mort. `ami` : un compagnon encore en vie, qui voudra le venger ; `trahi` : vous veniez de l'épargner.
-- Rend le vengeur, s'il y en a un.
function Rules.meurt(e: Etat, p: Personne, ami: Personne?, trahi: boolean): Personne?
    local etait_rival = p.rang > 0
    Rules.oublier(e, p)
    if not etait_rival or ami == nil or ami.paix then
        return nil
    end
    ami.motif = if trahi then "broken" else "loss"
    devenir(ami, "Hotheaded")
    ami.rancune = math.min(5, ami.rancune + 3)
    monter(e, ami, false)
    programmer(e, ami)
    ranger(e, ami)
    return ami
end

-- Un ami du rival est tombé pendant l'embuscade.
function Rules.deuil(p: Personne)
    if p.motif == nil or p.motif == "fight" then
        p.motif = "loss"
        devenir(p, "Hotheaded")
        p.rancune = math.min(5, p.rancune + 1)
    end
end

-- Qui revient maintenant ? Un rival prêt d'abord ; sinon, une fois sur quatre, un simple survivant.
function Rules.prochain(e: Etat, x: number, y: number): Personne?
    if e.t - e.embuscade < Rules.ENTRE_RETOURS then
        return nil
    end
    local choix: Personne? = nil
    local poids = -1
    for _, p in e.gens do
        if not p.paix and (p.rang > 0 or p.rancune > 0) then
            -- Il attaque sur le territoire de son gang ; ailleurs, seulement si rien n'est arrivé depuis longtemps.
            local pret = p.retour
            if not Rules.pres_de_chez_lui(p, x, y) then
                pret = math.max(pret, p.vu + Rules.TRAQUE, e.embuscade + Rules.TRAQUE)
            end
            if p.rang == 0 then
                pret += Rules.RETOUR_MAX
            end
            local v = valeur(p) + (e.t - pret) / 600
            if e.t >= pret and v > poids then
                choix, poids = p, v
            end
        end
    end
    return choix
end

function Rules.pres_de_chez_lui(p: Personne, x: number, y: number): boolean
    for _, r in (Data.GANGS :: any)[p.gang].repaires do
        if (r.x - x) ^ 2 + (r.y - y) ^ 2 < Rules.TERRITOIRE ^ 2 then
            return true
        end
    end
    return false
end

-- Le repaire de son gang le plus proche du lieu de la rencontre.
function Rules.situer(p: Personne, x: number, y: number)
    local mieux = math.huge
    for _, r in (Data.GANGS :: any)[p.gang].repaires do
        local d = (r.x - x) ^ 2 + (r.y - y) ^ 2
        if d < mieux then
            mieux, p.zone = d, r.nom
        end
    end
end

-- Où se tient chaque rival : le repaire qu'il dirige, sinon le plus proche de votre rencontre. Par uid.
-- À plusieurs au même endroit, les icônes sont côte à côte, toujours dans le même ordre.
Rules.ECART = 25 -- m entre deux icônes d'un même repaire
export type Occupe = { x: number, y: number, z: number, texte: string, gang: string, lieu: string }
function Rules.repaires_occupes(e: Etat, presents: { [number]: any }?): { [number]: Occupe }
    local r: { [number]: Occupe } = {}
    local gens = table.clone(e.gens)
    table.sort(gens, function(a, b)
        return a.uid < b.uid
    end)
    local places: { [string]: number } = {}
    for _, p in gens do
        if p.rang > 0 and not p.paix and not p.secret and (presents == nil or presents[p.uid] == nil) then
            for _, d in (Data.GANGS :: any)[p.gang].repaires do
                if d.nom == (p.repaire or p.zone) then
                    local n = places[d.nom] or 0
                    places[d.nom] = n + 1
                    r[p.uid] = { x = d.x + n * Rules.ECART, y = d.y, z = d.z, texte = Rules.fiche(p), gang = p.gang,
                        lieu = d.nom }
                end
            end
        end
    end
    return r
end

-- La bulle au survol : son nom, puis une information par ligne.
Rules.TITRE = "%s" -- mise en forme du nom
function Rules.bulle(p: Personne): string
    local f, faible, inconnu = constats(p)
    return table.concat({ string.format(Rules.TITRE, Rules.affiche(p)), "Gang: " .. Rules.nom_gang(p.gang),
        "Level: " .. p.rang, "Skills: " .. f, "Weakness: " .. (if inconnu then "???" else faible or "None") }, "~n~")
end

-- Toutes les bulles, pour src/rivals.c : « nom sur la carte », 0x1F, « bulle », 0x1E ; en hexadécimal.
function Rules.bulles(e: Etat): string
    local l = {}
    for _, p in e.gens do
        if p.rang > 0 and not p.paix and not p.secret then
            table.insert(l, Rules.affiche(p) .. "\31" .. Rules.bulle(p) .. "\30")
        end
    end
    return (string.gsub(table.concat(l), ".", function(c)
        return string.format("%02x", string.byte(c))
    end))
end

-- Un rival chez lui, si un de ses repaires est à moins de `rayon`. Le plus marquant d'abord.
export type Repaire = { nom: string, x: number, y: number, z: number }
function Rules.chez_lui(e: Etat, x: number, y: number, rayon: number): (Personne?, Repaire?)
    local qui: Personne?, ou: Repaire? = nil, nil
    for _, p in e.gens do
        if p.rang > 0 and not p.paix and not p.secret and e.t - p.vu >= Rules.VISITE and (qui == nil or valeur(p) > valeur(qui)) then
            for _, d in (Data.GANGS :: any)[p.gang].repaires do
                if d.nom == (p.repaire or p.zone) and (d.x - x) ^ 2 + (d.y - y) ^ 2 < rayon ^ 2 then
                    qui, ou = p, d
                end
            end
        end
    end
    return qui, ou
end

-- Où il se tient chez lui : les plus réputés à l'intérieur, les autres dehors.
function Rules.dedans(p: Personne): boolean
    return p.rang >= 3 or p.repaire ~= nil
end

-- Combien d'hommes avec lui chez lui : toujours au moins un, deux s'il dirige l'endroit.
function Rules.garde(p: Personne): number
    return math.clamp(Rules.equipe(p), if p.repaire then 2 else 1, 3)
end

-- À quelle distance il vous reconnaît, chez lui.
function Rules.regard(p: Personne): number
    local d = if p.caractere == "Hotheaded" then 25 elseif p.caractere == "Cautious" then 8 else 12
    return if p.faiblesse == "myope" then d / 2 else d
end

-- Part de sa santé sous laquelle il se rend, et (le prudent) sous laquelle il prend la fuite.
function Rules.seuil(p: Personne): number
    return if p.caractere == "Hotheaded" or Rules.a_force(p, "tenace") then 0.25 else 0.5
end
function Rules.seuil_fuite(p: Personne): number?
    if Rules.a_force(p, "tenace") then
        return nil
    end
    return if p.caractere == "Cautious" then 0.7 elseif p.faiblesse == "lache" then 0.6 else nil
end

-- Ce qu'il avait sur lui, en dollars.
function Rules.butin(p: Personne): number
    local base = if p.rang >= 3 then 2500 elseif p.rang == 2 then 900 else 300
    if p.repaire ~= nil then
        base *= 1.5
    end
    return math.floor(base * (1 + Rules.tirer(50) / 100))
end

-- Pourquoi il vient, d'après ce qui s'est passé entre vous.
function Rules.bilan(p: Personne): string
    if p.motif == "broken" then
        return "You broke your word, and a friend of theirs died for it."
    elseif p.motif == "loss" then
        return "You killed a friend of theirs."
    elseif p.motif == "shame" then
        return "You kept hitting them after they gave up."
    elseif p.epargnes > 0 then
        return if p.epargnes == 1 then "You let them walk once, but they came back anyway."
            else "You keep letting them walk, and they keep coming back."
    elseif p.victoires > 0 and p.fuites > 0 then
        return "You've both taken beatings, and they want to settle it."
    elseif p.victoires > 0 then
        return if p.victoires == 1 then "They put you down once, and they liked it."
            else "They've put you down before, more than once."
    elseif p.fuites == 1 then
        return "They walked away from you once, and now they want a rematch."
    elseif p.fuites > 1 then
        return "You keep failing to finish them off."
    elseif p.origine == "club" then
        return "You beat them in the ring, and now they want a rematch."
    end
    return ""
end

-- Combien d'hommes avec lui, armés ou non.
Rules.ESSAI_AUTO = true -- K : toujours en voiture et accompagné, pour tout voir
function Rules.equipe(p: Personne): number
    local n = if p.rang >= 3 then 1 + Rules.tirer(2) elseif p.rang == 2 then Rules.tirer(2)
        elseif Rules.tirer(5) <= 2 then 1 else 0
    if p.caractere == "Loyal" then
        n = math.min(3, n + 1) -- ses amis le suivent
    elseif p.caractere == "Bold" then
        n = math.min(1, n) -- il préfère régler ça lui-même
    end
    return if p.motif == "loss" or p.motif == "broken" then math.max(2, n) else n
end

-- En voiture ? Seul, rarement ; à plusieurs, le plus souvent. Toujours la même voiture pour un même rival.
function Rules.en_voiture(hommes: number): boolean
    return Rules.tirer(100) <= (if hommes > 0 then 70 else 25)
end

local VOITURES = { "granger", "cavalcade3", "landstalker2", "baller2", "dubsta", "burrito" }
function Rules.voiture(p: Personne, essai: number): string
    return VOITURES[(p.uid + essai) % #VOITURES + 1]
end

-- Armes du jeu. La sienne dépend de son rang, et reste la même tant qu'il n'en change pas. nil : ses poings, ou ce
-- que le jeu lui a donné.
Rules.ARMES = {
    [0x29E48687] = "Baseball Bat", [0x4969611C] = "Combat Knife", [0xED6E6008] = "Machete",
    [0x5875B5DC] = "Klose K17",
    [0x58A6DAA2] = "Klose K17 MCD",
    [0x63701876] = "Duke 1922",
    [0x29EB8AE0] = "Kalinga .50",
    [0x362C337E] = "Girardi ES9",
    [0x9FCAD864] = "Schlamm DRX",
    [0xA0F6D6A7] = "Nipper .38",
    [0x63900E61] = "Mustang .357",
    [0xB0942FB7] = "H&L .38",
    [0x9B877501] = "Vom Feuer VF5",
    [0x241C85A2] = "Wortham W-10",
    [0x817F229B] = "Zhang Wu Type 9",
    [0x3B209582] = "Deever Tech DSG",
    [0x42A2194A] = "Schlamm DW-9",
    [0x5EA6E528] = "BZI Vatra",
    [0x01B42DD9] = "Kozlov Hind",
    [0x5DD5E66D] = "Kozlov KZ-59",
    [0x298D4E30] = "Duke 556",
    [0xB371B958] = "Vom Feuer VF-G1",
    [0xACBF3E81] = "Hillinger M306",
    [0xF238661C] = "Moreland 850",
    [0xF6A49C8C] = "Shrewsbury Hobo",
    [0x3A7F4DE1] = "Shrewsbury Drifter",
    [0x2E40179C] = "Girardi AZ1200",
} :: { [number]: string }
Rules.MUNITIONS = {
    [0x5875B5DC] = 120,
    [0x58A6DAA2] = 200,
    [0x63701876] = 90,
    [0x29EB8AE0] = 70,
    [0x362C337E] = 120,
    [0x9FCAD864] = 120,
    [0xA0F6D6A7] = 90,
    [0x63900E61] = 60,
    [0xB0942FB7] = 60,
    [0x9B877501] = 250,
    [0x241C85A2] = 250,
    [0x817F229B] = 250,
    [0x3B209582] = 250,
    [0x42A2194A] = 250,
    [0x5EA6E528] = 250,
    [0x01B42DD9] = 210,
    [0x5DD5E66D] = 210,
    [0x298D4E30] = 210,
    [0xB371B958] = 210,
    [0xACBF3E81] = 80,
    [0xF238661C] = 80,
    [0xF6A49C8C] = 60,
    [0x3A7F4DE1] = 60,
    [0x2E40179C] = 80,
} :: { [number]: number }
-- Par gang : l'arme de poing (rang 2, et ses hommes), et les trois armes de ses grands noms (rang 3).
Rules.ARSENAL = {
    ["S4S"] = { poing = 0x5875B5DC, grandes = { 0x241C85A2, 0x58A6DAA2, 0x01B42DD9 } }, -- San4San : Klose K17, Wortham W-10, Klose K17 MCD, Kozlov Hind
    ["M7"] = { poing = 0xA0F6D6A7, grandes = { 0x817F229B, 0x5DD5E66D, 0xF238661C } }, -- M7 : Nipper .38, Zhang Wu Type 9, Kozlov KZ-59, Moreland 850
    ["Kingfishers"] = { poing = 0xB0942FB7, grandes = { 0xF238661C, 0x3A7F4DE1, 0xACBF3E81 } }, -- Kingfishers : H&L .38, Moreland 850, Shrewsbury Drifter, Hillinger M306
    ["FinalChapter"] = { poing = 0x63900E61, grandes = { 0xF6A49C8C, 0x298D4E30, 0x5EA6E528 } }, -- Final Chapter : Mustang .357, Shrewsbury Hobo, Duke 556, BZI Vatra
    ["Kolt"] = { poing = 0x9FCAD864, grandes = { 0x9B877501, 0x298D4E30, 0x2E40179C } }, -- Kolt & Associates : Schlamm DRX, Vom Feuer VF5, Duke 556, Girardi AZ1200
    ["Polilla"] = { poing = 0x362C337E, grandes = { 0x5DD5E66D, 0x01B42DD9, 0x5EA6E528 } }, -- La Polilla Negra : Girardi ES9, Kozlov KZ-59, Kozlov Hind, BZI Vatra
    ["PTT"] = { poing = 0x5875B5DC, grandes = { 0x3B209582, 0x58A6DAA2, 0x42A2194A } }, -- PTT Youngin$ : Klose K17, Deever Tech DSG, Klose K17 MCD, Schlamm DW-9
    ["Guardia"] = { poing = 0x63701876, grandes = { 0x9B877501, 0xB371B958, 0x29EB8AE0 } }, -- Guardia Brothers : Duke 1922, Vom Feuer VF5, Vom Feuer VF-G1, Kalinga .50
} :: { [string]: { poing: number, grandes: { number } } }
function Rules.arme(p: Personne, chef: boolean): number?
    local rang = if p.motif == "broken" then math.max(2, p.rang) else p.rang
    local a = Rules.ARSENAL[p.gang]
    if chef then
        if p.caractere == "Resourceful" then
            rang = math.min(Rules.RANG_MAX, rang + 1) -- toujours mieux armé que sa réputation
        end
        local k = p.uid % 3
        if rang >= 3 then
            return a.grandes[k + 1]
        elseif rang == 2 then
            return if k == 0 then 0xED6E6008 else a.poing
        end
        return if k == 0 then nil elseif k == 1 then 0x29E48687 else 0x4969611C
    end
    if rang >= 3 then
        return a.poing
    elseif rang == 2 then
        return if Rules.tirer(2) == 1 then a.poing else 0x29E48687
    end
    return if Rules.tirer(2) == 1 then 0x29E48687 else nil
end

-- Santé en plus : légère, pour ne pas en faire un « sac à balles ». Précision de 0 à 100.
function Rules.force(p: Personne): (number, number)
    local audace = p.caractere == "Bold"
    local plus = 1.5 + 0.25 * p.rang + (if audace then 0.25 else 0)
        + (if Rules.a_force(p, "solide") then 0.5 elseif p.faiblesse == "fragile" then -0.4 else 0)
    local precision = 25 + 10 * p.rang + (if audace then 5 else 0)
        + (if Rules.a_force(p, "precis") then 25 elseif p.faiblesse == "myope" then -20 else 0)
    return plus, math.clamp(precision, 5, 90)
end

-- Ses coups et ses balles contre vous ; son allure.
function Rules.degats(p: Personne): number
    return if Rules.a_force(p, "brutal") then 1.35 else 1
end
function Rules.allure(p: Personne): number
    return if Rules.a_force(p, "rapide") then 1.12 elseif p.faiblesse == "lent" then 0.85 else 1
end

-- Grenades : seulement les plus réputés, et peu.
Rules.GRENADE = 0xC24E18BF -- « Frag Grenade »
function Rules.grenades(p: Personne): number
    return if p.rang >= Rules.RANG_MAX then 2 else 0
end

-- Un rival qu'on n'a pas croisé depuis longtemps prend la tête d'un repaire de son gang (une seule fois).
function Rules.promouvoir(e: Etat): Personne?
    for _, p in e.gens do
        if p.rang > 0 and not p.paix and p.repaire == nil and e.t - p.vu >= Rules.PROMOTION then
            local liste = (Data.GANGS :: any)[p.gang].repaires
            p.repaire = liste[Rules.tirer(#liste)].nom
            p.rang = math.min(Rules.RANG_MAX, p.rang + 1)
            return p
        end
    end
    return nil
end

-- Modèle pour un compagnon : même gang.
function Rules.modele_ami(p: Personne): string
    local h = (Data.GANGS :: any)[p.gang].hommes
    return h[Rules.tirer(#h)]
end

-- Essai (K) : quelqu'un d'un gang où vous n'avez pas encore d'ennemi.
Rules.ESSAI_RIVAUX = 3
function Rules.modele_essai(e: Etat): string
    local libres = {}
    for cle in pairs(Data.GANGS :: any) do
        local pris = false
        for _, p in Rules.ennemis(e) do
            pris = pris or p.gang == cle
        end
        if not pris then
            table.insert(libres, cle)
        end
    end
    local h = (Data.GANGS :: any)[libres[Rules.tirer(#libres)] or "M7"].hommes
    return h[Rules.tirer(#h)]
end

-- Message d'un numéro inconnu, avant l'embuscade. D'abord ce qui vient de se passer entre vous (humiliation, épargne,
-- revanche), sinon la manière dont il est devenu votre rival ; une fois sur trois, on revient à cette origine.
local ORIGINES: { [string]: { string } } = {
    broken = { "You gave your word. Then you broke it. We're coming.",
        "My friend was on the ground. You let them go, then shot them. I saw it.",
        "They had their hands up. You remember that? I do." },
    loss = { "You killed a friend of mine. Look over your shoulder.", "The funeral was this morning. You're next.",
        "I was there when you killed them. You didn't look at me. You should have." },
    beat = { "How's the head? Round two, soon.", "I put you down once. It was easy.",
        "You still walking around? I'll fix that." },
    escaped = { "You keep missing. I won't.", "Still breathing. No thanks to you.", "I got away from you before. I'm done running." },
    fight = { "Remember me? We didn't finish our fight.", "You should've checked I was dead.",
        "I still have the marks from that fight. You'll get yours." },
    club = { "You got lucky in that ring. There's no bell out here.", "Enjoy the cheering? Nobody's going to cheer for the next one.",
        "I lost money on that fight. And teeth. You owe me both." },
}
local HUMILIE = { "Everyone saw me with my hands up. Now they'll see you.", "Still laughing? Keep laughing.",
    "You should've let me walk away quietly." }
local EPARGNE = { "You should've finished it when I had my hands up.", "You think letting me go makes us even?" }

-- La fin du texto : il est en route, dit à sa manière.
local EN_ROUTE: { [string]: { string } } = {
    Cautious = { "I've been watching you for a while.", "Don't bother looking for me. I already see you." },
    Hotheaded = { "I'm coming right now. Don't you move.", "Stay there. STAY THERE." },
    Resourceful = { "Took me one phone call to find you.", "You're easy to find. Did you know that?" },
    Loyal = { "The whole crew knows where you are.", "You mess with one of us, you get all of us." },
    Bold = { "I'm on my way. Thought I'd be polite about it.", "Few minutes. Fix your hair." },
}
-- Vous lui avez échappé : ce qu'il vous écrit peu après.
local ECHAPPE: { [string]: { string } } = {
    Cautious = { "I let you go. I learned what I needed.", "You've done this before. Noted.", "No rush. I know your habits now." },
    Hotheaded = { "COME BACK HERE", "You run now? RUN. See how far you get.", "Coward. You hear me? COWARD." },
    Resourceful = { "Nice exit. It won't be there next time.", "You lost me once. I don't get lost twice.", "Okay. New plan, then." },
    Loyal = { "You can run. The crew doesn't forget.", "Everybody saw you run. Everybody.", "I've got people all over this town. Sleep well." },
    Bold = { "Leaving already? We were just getting started.", "Didn't take you for a runner.", "Same time next week?" },
}
function Rules.echappe(p: Personne): string
    local l = ECHAPPE[p.caractere] or ECHAPPE.Bold
    return l[Rules.tirer(#l)]
end

function Rules.texto(p: Personne): string
    local l = EN_ROUTE[p.caractere] or EN_ROUTE.Bold
    return Rules.menace(p) .. " " .. l[Rules.tirer(#l)]
end

function Rules.menace(p: Personne): string
    local origine = p.origine or p.motif or (if p.victoires > p.fuites then "beat" elseif p.fuites >= 2 then "escaped" else "fight")
    local l = ORIGINES[origine] or ORIGINES.fight
    if Rules.tirer(3) > 1 then
        if p.motif == "shame" then
            l = HUMILIE
        elseif p.motif == "broken" or p.motif == "loss" then
            l = ORIGINES[p.motif]
        elseif p.epargnes > 0 then
            l = EPARGNE
        elseif p.victoires > p.fuites then
            l = ORIGINES.beat
        elseif p.fuites >= 3 then
            l = ORIGINES.escaped
        end
    end
    return l[Rules.tirer(#l)]
end

return Rules
