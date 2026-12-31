--!strict
-- Rivals : des membres de gang qui se souviennent de vous et reviennent.
--
-- * Un membre de gang qui vous met à terre, ou qui survit à un vrai combat contre vous, devient un rival : nom,
--   surnom, caractère, rang de 1 à 3, rancune.
-- * Plus tard, il vous envoie un texto (mod Contracts), et arrive 3 minutes après ; il vient à pied ou en voiture, seul ou avec
--   un à trois hommes, armé selon son rang.
-- * À terre, il se rend : « Greet » (affiché « Spare ») l'épargne, une fois tous ses hommes hors d'état de nuire ; continuer à le frapper sans le tuer l'humilie ; l'abattre le tue. L'épargner, l'achever ou le trahir fait bouger le
--   « Criminal Profile » (jeu de base) du personnage que vous jouez, Jason ou Lucia.
-- * Une icône marque son repaire sur la carte : approchez, il y est, à la place d'un homme du
--   gang (à l'intérieur s'il est réputé). Présent, c'est lui qu'elle suit.
-- * Son caractère se voit : le prudent fuit blessé, la tête brûlée fonce et se rend tard, le loyal vient accompagné, l'audacieux
--   presque seul mais solide, le débrouillard mieux armé. Il a sur lui de l'argent, qu'on prend en le fouillant (action du jeu) ou au pickpocket.
-- * Il a une force et une faiblesse, notées sur sa fiche (carte) après un premier combat ; s'il vous échappe, il monte et gagne parfois une force de plus.
-- * Vous conduisez : il vous prend en chasse, puis se bat à pied si vous vous arrêtez. Au rang 3, il a des grenades.
-- * Aucun affichage maison : notifications et actions du jeu. Rien pendant les missions. Les repaires ne changent pas.
--
-- Règles : lib/rivals_rules.luau (d'après Perpetuity, licence MIT). Script VISE (Luau).

local Prompt = require("prompt_helpers")
local Carte = require("rivals_carte")
local Rules = require("rivals_rules")
local Saves = require("rivals_saves")
local Tenue = require("rivals_tenue")
local NpcDirector = require("npc_director")
local Voiture = require("rivals_voiture")

type Personne = Rules.Personne

-- ESSAI : une ligne du menu de VISE fait venir un rival tout de suite (le crée s'il n'y en a pas). Mettre à false une fois le mod réglé.
local ESSAI = true

local function log(m: string)
    vise.log("rivals: " .. m)
end

if not vise.native.available() then
    log("pas de jeu ici (hôte hors ligne) : rien à faire")
    return
end

local AUCUN = string.rep("\0", 16)
local SANTE_A_TERRE = 20

local function appel(nom: string, sig: string, ...: any): (boolean, ...any)
    return pcall(vise.native.call, nom, sig, ...)
end

local function vrai(nom: string, sig: string, ...: any): boolean
    local ok, v = appel(nom, sig, ...)
    return ok and v == true
end

local function entite(v: any): string?
    return if type(v) == "string" and #v == 16 and v ~= AUCUN then v else nil
end

local function joueur(): string?
    local ok, ped = appel("PLAYER::PLAYER_PED_ID", "->h")
    return if ok then entite(ped) else nil
end

local function existe(e: string): boolean
    return vrai("ENTITY::DOES_ENTITY_EXIST", "h->b", e)
end

local function sante(e: string): number?
    local ok, n = appel("ENTITY::GET_ENTITY_HEALTH", "h->i32", e)
    return if ok and type(n) == "number" then n else nil
end

local function position(e: string): (number?, number, number)
    local ok, x, y, z = appel("ENTITY::GET_ENTITY_COORDS", "h,b->v3", e, true)
    if ok and type(x) == "number" and type(y) == "number" and type(z) == "number" then
        return x, y, z
    end
    return nil, 0, 0
end

local function modele(e: string): string?
    local ok, m = appel("ENTITY::GET_ENTITY_MODEL", "h->u64", e)
    return if ok and type(m) == "string" then string.upper(m) else nil
end

-- Assommé ou hors de combat, mais vivant. (IS_PED_IN_WRITHE et IS_PED_DEAD_OR_DYING figent le jeu : ne pas les utiliser.)
-- « WAS_PED_KNOCKED_OUT » peut rester vrai une fois relevé : il faut aussi qu'il soit au sol.
local function a_terre(e: string): boolean
    if not vrai("PED::WAS_PED_KNOCKED_OUT", "h->b", e) and not vrai("PED::IS_PED_INCAPACITATED", "h->b", e) then
        return false
    end
    return (vrai("PED::IS_PED_RAGDOLL", "h->b", e) or vrai("PED::_IS_PED_LYING_DOWN", "h->b", e)
        or vrai("PED::_IN_DOWNED_MOTION_STATE", "h->b", e)) and not vrai("TASK::IS_PED_GETTING_UP", "h->b", e)
end

-- Allongé, K.O. ou non : tant qu'il l'est, il ne s'est pas échappé.
local function allonge(e: string): boolean
    return vrai("PED::_IS_PED_LYING_DOWN", "h->b", e) or vrai("PED::_IN_DOWNED_MOTION_STATE", "h->b", e)
        or vrai("PED::IS_PED_INCAPACITATED", "h->b", e)
end

-- Depuis assez longtemps au sol pour être vaincu, et pas seulement tombé.
local function vaincu(e: string, ped: string, depuis: number): boolean
    return depuis > (if vrai("PED::IS_PED_IN_COMBAT", "h,h->b", e, ped) then 3 else 1.5)
end

-- Personnages autour du joueur (tableau du jeu, comme dans dealers.luau).
local function autour(ped: string): { string }
    local res: { string } = {}
    local sortie = buffer.create(16)
    if not appel("PED::GET_PED_NEARBY_PEDS", "h,buf,i32->", ped, sortie, -1) then
        return res
    end
    local adresse = buffer.readu32(sortie, 0) + buffer.readu32(sortie, 4) * 0x100000000
    if adresse < 0x10000 or adresse >= 0x7FFFFFFFF000 then
        return res
    end
    local tete = vise.memory.read(adresse, 16)
    if tete == nil then
        return res
    end
    local n = math.clamp(buffer.readu32(tete, 12), 0, 128)
    local contenu = vise.memory.read(adresse, 8 + 16 * (n + 1))
    if contenu == nil then
        return res
    end
    for i = 8, buffer.len(contenu) - 16, 16 do
        local h = buffer.readstring(contenu, i, 16)
        if h ~= AUCUN and h ~= ped then
            table.insert(res, h)
        end
    end
    return res
end

-- ---------------------------------------------------------------------------------------------
-- Mémoire
-- ---------------------------------------------------------------------------------------------
-- Chaque sauvegarde du jeu a ses rivaux : rangés quand le jeu enregistre, repris quand il charge (rivals_saves).
local etat = Rules.neuf()
local a_reprendre: any = nil -- état de la partie qui vient d'être chargée
local saves = Saves.creer(function(cle: string): any
    return vise.storage.get(cle)
end, function(cle: string, v: any): boolean
    local ok, bien = pcall(vise.storage.set, cle, v)
    if not ok or bien ~= true then
        log("écriture refusée (" .. cle .. ") : " .. tostring(bien))
    end
    return ok and bien == true
end, log)

-- « courant » : les derniers rivaux connus. Écrit seulement quand quelque chose change, une fois la partie chargée.
local charge = false
local gardee = ""
local function garder_courant()
    if not charge or a_reprendre ~= nil then
        return
    end
    local n = Rules.empreinte(etat)
    if n ~= gardee and pcall(vise.storage.set, "courant", etat) then
        gardee = n
    end
end

-- Script rechargé en pleine partie (mise à jour du mod) : ce n'est pas la partie qui est rechargée. Sans ce relais, l'état
-- repartait de la dernière sauvegarde, et un rival tué depuis revenait.
local relais: any = vise.storage.get("relais")
pcall(vise.storage.set, "relais", false)
if type(relais) ~= "table" or type(relais.t) ~= "number" or math.abs(vise.time.now() - relais.t) > 15 or type(relais.etat) ~= "table" then
    relais = nil
end
local chargements = 0 -- parties chargées depuis le lancement du jeu

-- Sans le module natif (Windows), personne ne dit quelle sauvegarde est chargée : une seule liste, « courant », pour toutes.
local ATTENTE_MODULE = 20 -- secondes de jeu ; présent, le module parle toutes les 5 s
local entendu, sans_module = false, 0.0
local function reprendre_sans_module(dt: number)
    if entendu or charge then
        return
    end
    sans_module += dt
    if sans_module >= ATTENTE_MODULE then
        charge = true
        a_reprendre = if relais ~= nil then relais.etat else Rules.reunir(Rules.relire(vise.storage.get("courant")), etat)
        relais = nil
        log("pas de module : une seule liste de rivaux pour toutes les sauvegardes")
    end
end

-- PROVISOIRE (25/12) : tué ce soir-là, revenu à cause du défaut ci-dessus. Une seule fois, à retirer ensuite.
local function corriger()
    if vise.storage.get("corrige2512") ~= nil then
        return
    end
    local function sans(gens: { any }): boolean
        for i, p in gens do
            if p.nom == "Emmett Holmes" and p.surnom == "No Lifejacket" then
                table.remove(gens, i)
                return true
            end
        end
        return false
    end
    local f = vise.storage.get("s.SARC0015")
    if type(f) == "table" and type(f.etat) == "table" and type(f.etat.gens) == "table" and sans(f.etat.gens) then
        pcall(vise.storage.set, "s.SARC0015", f)
    end
    if sans(etat.gens) then
        log("No Lifejacket retiré : vous l'aviez tué")
    end
    pcall(vise.storage.set, "corrige2512", true)
end

-- PROVISOIRE (24/12) : la partie commencée ce jour avait reçu les rivaux de l'ancienne, et l'emplacement automatique
-- 15 les contient. Ils retournent dans l'emplacement 12, celui de l'ancienne partie. Une seule fois.
local function separer(avant: any, id: string)
    local auto, vieux = vise.storage.get("s.SARC0015"), vise.storage.get("s.SARC0012")
    if vise.storage.get("separe") ~= nil or type(auto) ~= "table" or type(vieux) ~= "table" or avant.partie ~= nil
        or auto.version < 306 or auto.etat.partie ~= nil then
        return
    end
    local n = Rules.reunir(Rules.relire(vieux.etat), avant)
    saves.ranger("SARC0012", vieux.version, n)
    local vide = Rules.neuf()
    vide.t, vide.partie = auto.etat.t, id
    saves.ranger("SARC0015", auto.version, vide)
    pcall(vise.storage.set, "separe", true)
    log(string.format("parties séparées : %d rivaux rendus à l'ancienne", #n.gens))
end

vise.events.on("rivals.saves", function(m: any)
    entendu = true
    Rules.SURVOL = m.card == true
    -- Si une partie vient d'être chargée, c'est elle qu'un enregistrement immédiat concerne.
    local r = saves.message(m, if a_reprendre ~= nil then Rules.relire(a_reprendre) else etat)
    chargements = if type(m) == "table" and type(m.loads) == "number" then m.loads else chargements
    local suite = relais
    relais = nil
    if r ~= nil and suite ~= nil and suite.chargements == chargements then
        log("script rechargé en pleine partie : les rivaux continuent")
        a_reprendre = suite.etat
        charge = true
    elseif r ~= nil then
        local avant = if a_reprendre ~= nil then Rules.relire(a_reprendre) elseif charge then etat
            else Rules.relire(vise.storage.get("courant"))
        local partie = Rules.relire(r)
        if type(r) ~= "table" or r.v ~= 1 then
            -- Sauvegarde jamais vue : une autre histoire commence, sans les rivaux de la précédente.
            partie.partie = string.format("p%06d%06d", math.random(0, 999999), math.random(0, 999999))
            separer(avant, partie.partie)
            saves.ranger(m.slot, m.version, partie)
            log("nouvelle partie : aucun rival au départ")
            a_reprendre = partie
        elseif partie.partie ~= avant.partie then
            a_reprendre = partie -- une autre partie que celle d'avant : chacune garde les siens
        else
            local n = #partie.gens
            a_reprendre = Rules.reunir(partie, avant)
            if #a_reprendre.gens > n then
                log(string.format("%d personne(s) absente(s) de cette sauvegarde, gardée(s)", #a_reprendre.gens - n))
            end
        end
        charge = true
    end
end)

-- ---------------------------------------------------------------------------------------------
-- Messages : notifications et SMS du jeu, un à la fois, jamais pendant une mort ou une pause
-- ---------------------------------------------------------------------------------------------
local file: { string } = {}
local silence = 5.0

-- `p` : de qui on parle. Un nouveau rival se tait jusqu'à son premier texto.
local function notifier(texte: string, p: Personne?)
    if p ~= nil and p.secret then
        log("pas annoncé, vous ne le connaissez pas encore : " .. texte)
        return
    end
    log("annonce : " .. texte)
    table.insert(file, texte)
end

-- Un texto du jeu (mod Contracts). Faux s'il n'a pas pu partir.
local function texter(p: Personne, texte: string): boolean
    local ok, parti = pcall(function(): any
        return vise.exports.call("contrats.texto", Rules.affiche(p), texte)
    end)
    if ok and parti == true then
        p.secret = nil -- à partir d'ici, vous le connaissez : carte et annonces
        return true
    end
    return false
end

-- Vous lui avez échappé : il vous écrit un peu après, le temps de comprendre. Un seul message à la fois.
local DEPIT = 20.0 -- s
local depit: { p: Personne, reste: number }? = nil
local function echapper(p: Personne)
    if depit == nil then
        depit = { p = p, reste = DEPIT }
        log("vous avez échappé à " .. Rules.affiche(p))
    end
end

local function encadre(texte: string)
    local ok, id, raison = pcall((vise :: any).gameui.notice, "tip", texte, "", nil, 6)
    if not ok or not id then
        log("notification refusée : " .. tostring(if ok then raison else id))
    end
end

local function suivre_messages(dt: number, vivant: boolean)
    if not vivant then
        silence = math.max(silence, 6)
        return
    end
    silence -= dt
    if silence <= 0 and #file > 0 then
        encadre(table.remove(file, 1) :: string)
        silence = 6.5
    end
end

-- ---------------------------------------------------------------------------------------------
-- Profil criminel du personnage joué
-- ---------------------------------------------------------------------------------------------
local HEROS = {
    { nom = "Jason", fiche = 0x072B3FF4, cle = 0x257E5BAC },
    { nom = "Lucia", fiche = 0xD058819F, cle = 0x2FE5AF54 },
}

local function heros(ped: string): any
    for _, h in HEROS do
        local ok, fiche = appel("0xCFF4391AEED220A9", "u32->h", h.fiche)
        if ok and entite(fiche) ~= nil then
            local ok2, p = appel("0x9351E011CE38F58E", "h->h", fiche)
            if ok2 and p == ped then
                return h
            end
        end
    end
    return nil
end

local function note_profil(cle: number): number?
    local ok, v = appel("PLAYER::_GET_STORY_CHARACTER_TEMPERAMENT_VALUE", "u32->f32", cle)
    return if ok and type(v) == "number" and v == v and v >= -101 and v <= 11 then v else nil
end

-- Passe par un événement du jeu : c'est lui qui change la note et l'annonce à sa manière.
local function changer_profil(ped: string, e: { ev: number, secours: number }, raison: string)
    local h = heros(ped)
    local avant = if h ~= nil then note_profil(h.cle) else nil
    if avant == nil then
        log("profil criminel illisible : rien changé")
        return
    end
    local ok, err = appel("PLAYER::_ADD_STORY_CHARACTER_TEMPERAMENT_EVENT", "u32,u32,h->", h.cle, e.ev, AUCUN)
    local apres = note_profil(h.cle)
    local voie = "événement"
    if not ok or apres == avant then
        voie = "secours" .. (if ok then "" else " (" .. tostring(err) .. ")")
        appel("PLAYER::_ADD_STORY_CHARACTER_TEMPERAMENT_DELTA", "i32,i32,f32->", h.cle, e.secours, 0)
        apres = note_profil(h.cle)
    end
    log(string.format("profil criminel de %s (%s, %s 0x%08X) : %.1f -> %s", h.nom, raison, voie, e.ev, avant,
        tostring(apres)))
end

-- ---------------------------------------------------------------------------------------------
-- Suivi des combats
-- ---------------------------------------------------------------------------------------------
type Suivi = {
    h: string, modele: string, p: Personne?, role: string?, -- role : "chef" ou "ami" pendant une embuscade
    blesse: boolean, mordu: boolean, combat: number, sol: number?, mourant: number?, sante: number,
    dist: number, epargne: number?, tenue: string?, compte: boolean, allonge: boolean?, fini: boolean,
    rendu: number?, choix: string?, signes: string, mains: number?, reveil: number, vise: number, chute: number?, abri: number?, facon: number, tenu: boolean, venu: boolean, groupe: number?, assis: number?, -- rendu : il a levé les mains ; choix : ce que vous en avez fait
    bourse: boolean?, -- l'argent a été mis dans ses poches
    couche: number?, tours: number?, libre: number?, hors: boolean?, -- couche : au sol sans se relever depuis ; tours : supplications demandées au sol ; libre : depuis quand on peut l'épargner ; hors : homme du rival hors d'état de nuire
    baisse: number?, -- dernière fois que sa santé a baissé pendant que vous frappiez ou tiriez
    guet: boolean?, abattu: number?, tape: number?, -- rendu et de nouveau vulnérable ; dernier coup reçu de vous depuis
    fuite: number?, -- le prudent, blessé, a pris ses jambes à son cou
    grenades: number?, grenade_t: number, grenade_main: boolean, -- grenades : ce qu'il lui reste ; en main ou non
    pret: boolean, arme: number?, arme_etat: string, arme_t: number, -- pret : faux tant qu'il n'est pas arrivé
    -- compte : sa survie est déjà retenue ; fini : plus rien à surveiller
}
type Scene = {
    p: Personne, phase: string, depuis: number, quand: number, essais: number, attendus: number, venus: number,
    chef: Suivi?, amis: { Suivi }, ordre: number, en_vol: boolean,
    auto: boolean, creation: any, voiture: string?, echecs: number, occupes: number, arret: number,
    rapproches: number, but: { number }, trace: number, -- but : où va la voiture
    cherche: number?, sorties: number?, -- chez lui : secondes passées tout près sans aucune vue sur lui ; fois où on l'a ressorti
    places: number, poste: { activite: boolean, dedans: boolean }?, -- poste : la place d'un homme du gang, reprise par le rival
    refus: { [string]: number }?, maison: Rules.Repaire?, vu: number, -- maison : rencontre chez lui ; vu : secondes passées sous ses yeux
    pilote: Suivi?, chasse: number?, freine: number?, annonce: boolean?, -- poursuite : qui conduit, depuis quand, depuis quand vous êtes à pied
    jx: number?, jy: number?, jt: number?, immobile: number?, -- votre dernière place, et depuis quand vous êtes arrêté
    texto: boolean?, -- il vous a prévenu par texto : pas de notification à son arrivée
    essai: boolean, pose: any, sans_tenue: boolean, -- pose : remise de son apparence en cours
}

local suivis: { [string]: Suivi } = {}
local modeles: { [string]: string } = {}
local anciens: { [string]: boolean }? = nil -- déjà blessés par vous quand le mod démarre
local scene: Scene? = nil
local troupe = NpcDirector.Director.new()
local prochaine_visite = -1e6
local dernier_combat = -1e6
local dernier_coup = -1e6
local dernier_tir = -1e6
local moi: string? = nil
local mort = false

-- La partie native (src/rivals.c) lit cette ligne : elle met ce nom sur lui avec la fonction du jeu
-- et, tant qu'il se rend, « Spare » à la place de « Greet ».
local nomme = ""
local function nommer(h: string, p: Personne, se_rend: boolean)
    local l = (h .. (if se_rend then "1" else "0") .. Rules.affiche(p) .. "\n" .. Rules.nom_gang(p.gang)):gsub(".", function(c)
        return string.format("%02x", string.byte(c))
    end)
    if l ~= nomme then
        nomme = l
        pcall(vise.storage.set, "cible", l)
    end
end

local function finir_scene(raison: string)
    local s = scene
    if s ~= nil then
        if s.pose ~= nil then
            s.pose.annuler()
        end
        if s.creation ~= nil then
            s.creation.annuler()
        end
        if s.voiture ~= nil then
            if s.chasse ~= nil and s.phase == "route" then
                for _, q in { s.chef, table.unpack(s.amis) } :: { Suivi } do
                    if not q.fini and existe(q.h) then
                        Voiture.rester(q.h, false)
                        NpcDirector.clear_tasks(q.h) -- sinon ils vous poursuivraient encore
                    end
                end
                if s.pilote ~= nil and not s.pilote.fini and existe(s.pilote.h) then
                    Voiture.partir(s.voiture, s.pilote.h)
                end
            end
            Voiture.rendre(s.voiture)
        end
        log("rencontre terminée : " .. raison)
        scene = nil
        for _, h in troupe:peds() do
            troupe:release(h) -- rendu au jeu, qui le fait vivre puis disparaître
        end
        troupe:cleanup("release")
    end
end

-- Perdu de vue mais toujours là : si vous le recroisez, c'est encore lui.
local perdus: { [string]: Personne } = {}
local dernier_recroise = ""
local laisser_partir: (s: Suivi) -> ()
-- Il s'est rendu et attend votre choix : s'il n'aura jamais lieu (mission, chute, distance), il repart au lieu de rester à genoux.
local function liberer_rendu(s: Suivi)
    if s.rendu ~= nil and s.choix == nil and s.epargne == nil and not s.fini and s.p ~= nil and existe(s.h) then
        log("il s'était rendu : il repart, sans choix")
        laisser_partir(s)
    end
end
local function perdre_de_vue(s: Suivi)
    liberer_rendu(s)
    local p = s.p
    if p ~= nil and p.rang > 0 and existe(s.h) then
        perdus[s.h] = p
    end
    suivis[s.h] = nil
end

local function abandonner(raison: string)
    local s = scene
    if s ~= nil then
        if s.maison == nil or s.phase == "combat" then
            Rules.reporter(etat, s.p)
        end
        prochaine_visite = etat.t + 60
        finir_scene(raison)
    end
    for _, s in table.clone(suivis) do
        perdre_de_vue(s)
    end
end

local function suivre(h: string, m: string): Suivi
    local s: Suivi = {
        h = h, modele = m, p = nil, role = nil, blesse = false, mordu = false, combat = etat.t, sol = nil,
        mourant = nil, sante = sante(h) or 100, dist = 0, epargne = nil, rendu = nil, choix = nil, signes = "", mains = nil, reveil = -1e6, vise = -1e6, chute = nil, abri = nil, facon = 1, tenu = false, venu = false, groupe = nil, assis = nil,
        tenue = Tenue.lire(h), compte = false, fini = false,
        grenades = nil, grenade_t = 0, grenade_main = false,
        fuite = nil, pret = true, arme = nil, arme_etat = "", arme_t = 0,
    }
    suivis[h] = s
    return s
end

local function personne_de(s: Suivi): Personne?
    if s.p == nil then
        local p = Rules.inconnu(etat, s.modele)
        if p ~= nil then
            p.tenue = s.tenue
            local x, y = position(s.h)
            if x == nil and moi ~= nil then
                x, y = position(moi)
            end
            if x ~= nil then
                Rules.situer(p, x, y)
            end
            if s.tenue == nil then
                log("apparence illisible : " .. s.modele)
            end
        end
        s.p = p
    end
    return s.p
end

-- Revu juste après être sorti du suivi, il serait compté comme échappé une deuxième fois, puis une troisième.
local sorties: { [string]: number } = {}
local function a_survecu(s: Suivi)
    if s.compte then
        return
    end
    s.compte = true
    if s.epargne ~= nil or s.role == "ami" then
        return
    end
    local avant = sorties[s.h]
    sorties[s.h] = etat.t
    if avant ~= nil and math.abs(etat.t - avant) < 60 then
        return
    end
    if not s.blesse and s.p == nil then
        return
    end
    local p = personne_de(s)
    if p == nil then
        return
    end
    -- Venu pour vous, encore debout et sans chercher à fuir, il est loin : c'est vous qui êtes parti.
    local a_vous = s.role == "chef" and s.dist > 60 and s.fuite == nil and s.rendu == nil and existe(s.h)
        and not vrai("PED::IS_PED_FLEEING", "h->b", s.h)
    if a_vous then
        echapper(p)
    end
    if not s.blesse then
        Rules.reporter(etat, p)
        return
    end
    local r, appris = Rules.survit(etat, p, s.blesse, s.mordu)
    log(string.format("survivant : %s (%s), fuites %d, rang %d -> %s%s", Rules.affiche(p), p.gang, p.fuites, p.rang,
        tostring(r), if appris then ", nouvelle force : " .. appris else ""))
    if a_vous then
        return -- son texto le dit
    elseif r == "naissance" then
        notifier(string.format("You have a new rival: %s. They got away from you.", Rules.affiche(p)), p)
    elseif r == "rang" then
        notifier(string.format("%s got away again. They're making a name for themselves.", Rules.affiche(p)), p)
    elseif r == "rival" and appris ~= nil then
        notifier(string.format("%s got away again. They'll be better prepared next time.", Rules.affiche(p)), p)
    end
end

-- Le mod Gangs, s'il est là, tient votre relation avec chaque gang.
local function relation(p: Personne, acte: string)
    pcall(vise.exports.call, "gangs.evenement", p.gang, acte)
end

-- Ses poches sont celles du jeu : la même somme sert à la fouille et au pickpocket. -1 : le jeu n'a encore rien tiré.
local corps: { { h: string, nom: string, reste: number, t: number } } = {}
local function poches(h: string): number
    local ok, n = appel("ENTITY::_GET_LEFTOVER_LOOT_CASH_AMOUNT", "h->i32", h)
    return if ok and type(n) == "number" then n else -1
end

local function garnir(s: Suivi)
    local p = s.p
    if p == nil or p.rang == 0 or poches(s.h) >= 0 then
        return
    end
    local n = Rules.butin(p)
    local mis = vrai("ENTITY::_SET_LOOT_CASH_AMOUNT", "h,i32->b", s.h, n)
    if not s.bourse or mis then
        log(string.format("poches de %s : %d $%s", Rules.affiche(p), n, if mis then "" else " (refusé)"))
    end
    if mis then
        table.insert(corps, { h = s.h, nom = Rules.affiche(p), reste = n, t = etat.t })
    end
    s.bourse = true
end

-- Pour le journal : ce qui a été pris.
local function suivre_poches()
    for i = #corps, 1, -1 do
        local c = corps[i]
        if not existe(c.h) or c.reste == 0 or etat.t - c.t > 900 then
            table.remove(corps, i)
        else
            local n = poches(c.h)
            if n ~= c.reste then
                log(string.format("poches de %s : %d $ -> %d $", c.nom, c.reste, n))
                c.reste = n
            end
        end
    end
end

-- Un vrai rival, ou celui qui est venu exprès pour vous : il peut se rendre, et sa mort est annoncée.
local function compte_pour_vous(s: Suivi): boolean
    return s.p ~= nil and ((s.p :: Personne).rang > 0 or s.role == "chef")
end

local function lire(a: number, n: number): buffer?
    if a < 0x10000 or a >= 0x7FFFFFFF0000 then
        return nil
    end
    local ok, b = pcall(vise.memory.read, a, n)
    return if ok and type(b) == "buffer" and buffer.len(b) >= n then b else nil
end
local function adresse(b: buffer, i: number): number
    return buffer.readu32(b, i) + buffer.readu32(b, i + 4) * 0x100000000
end
-- Étiquettes de texte d'un objet du jeu (type -> texte), lues dans sa table triée ; 1.0.2.1, lecture seule.
local function etiquettes(objet: number): { [number]: number }
    local r: { [number]: number } = {}
    local g = lire(0x14ABB75A0, 8)
    local t = if g then lire(adresse(g, 0) + 0x110, 12) else nil
    if t == nil then
        return r
    end
    local base, bas, haut = adresse(t, 0), 0, buffer.readu16(t, 8)
    local n = haut
    while bas < haut do
        local milieu = (bas + haut) // 2
        local e = lire(base + milieu * 0x30, 4)
        if e == nil then
            return r
        elseif buffer.readu32(e, 0) < objet then
            bas = milieu + 1
        else
            haut = milieu
        end
    end
    local e = if bas < n then lire(base + bas * 0x30, 0x30) else nil
    if e == nil or buffer.readu32(e, 0) ~= objet then
        return r
    end
    for i = 0, math.min(buffer.readu16(e, 0x18), 32) - 1 do
        local l = lire(adresse(e, 0x10) + i * 0x18, 0x18)
        local v = if l and buffer.readu16(l, 0x10) > 0 then lire(adresse(l, 8), 4) else nil
        if l and v then
            r[buffer.readu32(l, 0)] = buffer.readu32(v, 0)
        end
    end
    return r
end
-- L'arme d'un rival tué garde son nom : « Severance's Klose K17 ». Le jeu a deux noms par modèle, l'un pour la roue, l'autre
-- pour l'arme au sol : la roue suit l'exemplaire que vous portez, le sol celui qui est près de vous, même si vous portez déjà
-- le même modèle. Rien d'autre n'est modifié, ni l'arme ni la partie.
local Trophees = (function()
    local T = {}
    local NOM_ROUE, NOM_AU_SOL = 0x73186832, 0x00DCA6E6 -- vus en jeu le 25/12 (0x6226C767 : la description, laissée au jeu)
    local PRISE, MAXI = 25, 12 -- mètres ; armes retenues
    local chutes: { { objet: number, nom: string, x: number, y: number, z: number, t: number } } = {}
    local parties: { [string]: { x: number, y: number, z: number, t: number } } = {} -- armes d'un rival que vous venez de lâcher
    local avant: { [string]: number }? = nil
    local poses: { [number]: { [number]: { nom: string, cle: number? } } } = { [NOM_ROUE] = {}, [NOM_AU_SOL] = {} }
    local chrono = 0

    local function objet_de(inv: number, id: string): number
        local f = buffer.create(64)
        if vrai("INVENTORY::INVENTORY_GET_INVENTORY_ITEM", "i32,buf,buf,b->b", inv, buffer.fromstring(id), f, false) then
            return buffer.readu32(f, 0x10)
        end
        return 0
    end
    -- Armes sur vous (identifiant -> modèle), et celle en main. nil si la lecture échoue.
    local function portees(ped: string): ({ [string]: number }?, string?)
        local ok, inv = appel("INVENTORY::_INVENTORY_GET_INVENTORY_ID_FROM_PED", "h->i32", ped)
        if not ok or type(inv) ~= "number" or inv == 0 or inv == -1 then
            return nil, nil
        end
        local r: { [string]: number }, main: string? = {}, nil
        local b = buffer.create(16)
        local function noter(): string
            local id = buffer.tostring(b)
            if id ~= string.rep("\0", 16) and r[id] == nil then
                local o = objet_de(inv, id)
                if o ~= 0 then
                    r[id] = o
                end
            end
            return id
        end
        if vrai("WEAPON::_GET_CURRENT_PED_WEAPON_GUID", "h,buf->b", ped, b) then
            main = noter()
        end
        for point = 0, 17 do
            for _, second in { false, true } do
                buffer.fill(b, 0, 0)
                if vrai("WEAPON::GET_PED_WEAPON_GUID_AT_ATTACH_POINT", "h,buf,i32,b->b", ped, b, point, second) then
                    noter()
                end
            end
        end
        return r, main
    end
    local function hexa(id: string): string
        return (string.gsub(id, ".", function(c)
            return string.format("%02x", string.byte(c))
        end))
    end
    local function renommer(genre: number, voulus: { [number]: string })
        local pont, faits = (vise :: any).gameui, poses[genre]
        if type(pont) ~= "table" or type(pont.text_override) ~= "function" then
            return
        end
        for objet, pose in table.clone(faits) do
            if voulus[objet] == nil then
                if pose.cle ~= nil then
                    pcall(pont.text_clear, pose.cle)
                end
                faits[objet] = nil
            end
        end
        for objet, nom in voulus do
            if faits[objet] == nil or faits[objet].nom ~= nom then
                local cle = etiquettes(objet)[genre]
                local ok, fait = pcall(pont.text_override, cle or 0, nom)
                local bon = cle ~= nil and ok and fait == true
                faits[objet] = { nom = nom, cle = if bon then cle else nil }
                log(string.format("nom %s : %08X devient %s%s", if genre == NOM_ROUE then "dans la roue" else "au sol", objet, nom,
                    if bon then "" else " (refusé)"))
            end
        end
    end

    -- Un rival vient de mourir : son arme est tombée près de lui.
    function T.tombe(p: Personne, objet: number, x: number, y: number, z: number)
        table.insert(chutes, { objet = objet, nom = Rules.court(p) .. "'s " .. Rules.ARMES[objet], x = x, y = y, z = z, t = etat.t })
        log("arme de rival au sol : " .. chutes[#chutes].nom)
    end
    function T.oublier() -- une autre partie est chargée
        table.clear(chutes)
        table.clear(parties)
        avant = nil
    end
    function T.nom(id: string): string?
        for _, a in etat.armes do
            if a.id == hexa(id) then
                return a.nom
            end
        end
        return nil
    end
    function T.suivre(ped: string, x: number, y: number, z: number, dt: number)
        chrono += dt
        if chrono < 0.5 then
            return
        end
        chrono = 0
        for i = #chutes, 1, -1 do
            if etat.t - chutes[i].t > 300 then
                table.remove(chutes, i)
            end
        end
        if #chutes == 0 and #etat.armes == 0 then
            avant = nil
            renommer(NOM_ROUE, {})
            renommer(NOM_AU_SOL, {})
            return
        end
        local sur_vous, main = portees(ped)
        if sur_vous == nil then
            return
        end
        local function a_portee(o: any, d: number): boolean
            return (o.x - x) ^ 2 + (o.y - y) ^ 2 + (o.z - z) ^ 2 < d * d
        end
        for id, objet in sur_vous do
            if avant ~= nil and avant[id] == nil and T.nom(id) == nil then
                local trouvee = false
                -- La même, que vous aviez lâchée ou lancée : le jeu lui donne un autre identifiant.
                for _, a in etat.armes do
                    local q = parties[a.id]
                    if not trouvee and a.objet == objet and q ~= nil and etat.t - q.t < 300 and a_portee(q, PRISE) then
                        trouvee, parties[a.id] = true, nil
                        a.id = hexa(id)
                        log("arme de rival reprise : " .. a.nom)
                    end
                end
                for i, c in chutes do
                    if not trouvee and c.objet == objet and a_portee(c, PRISE) then
                        trouvee = true
                        table.insert(etat.armes, { id = hexa(id), objet = objet, nom = c.nom })
                        if #etat.armes > MAXI then
                            table.remove(etat.armes, 1)
                        end
                        log("arme de rival ramassée : " .. c.nom)
                        table.remove(chutes, i)
                        break
                    end
                end
            end
        end
        local roue: { [number]: string }, sol: { [number]: string } = {}, {}
        local portes: { [string]: boolean } = {}
        for id in sur_vous do
            portes[hexa(id)] = true
        end
        for _, a in etat.armes do
            if portes[a.id] then
                roue[a.objet], parties[a.id] = a.nom, { x = x, y = y, z = z, t = etat.t }
            end
        end
        if main ~= nil and sur_vous[main] ~= nil then
            roue[sur_vous[main]] = T.nom(main) -- deux exemplaires du même modèle : celui en main décide
        end
        -- Au sol : l'arme de rival la plus proche ; sinon celle que vous portez, déjà prête si vous la lâchez.
        local pres: { [number]: number } = {}
        local function au_sol(objet: number, nom: string, o: any)
            local d = (o.x - x) ^ 2 + (o.y - y) ^ 2 + (o.z - z) ^ 2
            if d < PRISE * PRISE and d < (pres[objet] or math.huge) then
                sol[objet], pres[objet] = nom, d
            end
        end
        for objet, nom in roue do
            sol[objet] = nom
        end
        for _, c in chutes do
            au_sol(c.objet, c.nom, c)
        end
        for _, a in etat.armes do
            local q = parties[a.id]
            if q ~= nil and not portes[a.id] and etat.t - q.t < 300 then
                au_sol(a.objet, a.nom, q)
            end
        end
        local possedes: { [number]: boolean } = {}
        for _, objet in sur_vous do
            possedes[objet] = true
        end
        for objet, nom in sol do -- modèle que vous ne portez pas : la roue est prête avant que vous la ramassiez
            if not possedes[objet] then
                roue[objet] = nom
            end
        end
        renommer(NOM_ROUE, roue)
        renommer(NOM_AU_SOL, sol)
        avant = sur_vous
    end
    return T
end)()

local function est_mort(s: Suivi, ped: string)
    s.fini = true
    garnir(s) -- si le jeu les a remises à zéro en le déclarant mort
    local sc = scene
    if s.role == "ami" then
        if sc ~= nil then
            Rules.deuil(sc.p)
        end
        if s.p == nil then
            return
        end
        -- Il avait déjà un nom (vengeur du chef tué juste avant) : il meurt comme un rival, sinon il reviendrait.
    end
    local p = s.p
    if p == nil or table.find(etat.gens, p) == nil then
        return
    end
    -- Un compagnon encore debout reprend la querelle.
    local ami: Personne? = nil
    if sc ~= nil and sc.chef == s then
        for _, a in sc.amis do
            if ami == nil and not a.fini and existe(a.h) and (sante(a.h) or 0) > SANTE_A_TERRE then
                ami = personne_de(a)
            end
        end
    end
    -- Épargné, puis tué par vous (coups, balles ou voiture) : les traces de vos coups ont été effacées au moment du pardon.
    local trahi = s.epargne ~= nil and (etat.t - dernier_coup < 2
        or vrai("ENTITY::HAS_ENTITY_BEEN_DAMAGED_BY_ENTITY", "h,h,b,b->b", s.h, ped, true, true))
    local acheve = not trahi and (s.rendu ~= nil or s.sol ~= nil and etat.t - s.sol > 1.5) and etat.t - dernier_coup < 2 and s.dist < 40
    local rival = compte_pour_vous(s)
    -- Personne des siens n'a rien vu : avec Loose Ends, sa bande ne l'apprend que si on trouve le corps.
    local secret = false
    if ami == nil and p.rang > 0 and rival then
        local ok, suivi = pcall(vise.exports.call, "affaires.rival", s.h, s.modele, Rules.affiche(p))
        secret = ok and suivi == true
    end
    if trahi and ami == nil and not secret then
        ami = Rules.inconnu(etat, s.modele) -- quelqu'un de son gang l'apprend
    end
    local vengeur = Rules.meurt(etat, p, ami, trahi)
    log(string.format("mort : %s (rang %d, achevé %s, trahi %s, vengeur %s)", Rules.affiche(p), p.rang,
        tostring(acheve), tostring(trahi), if vengeur then Rules.affiche(vengeur) else "aucun"))
    if rival and s.arme ~= nil and s.arme_etat == "ok" then
        local ax, ay, az = position(s.h)
        if ax ~= nil then
            Trophees.tombe(p, s.arme, ax, ay :: number, az :: number)
        end
    end
    if rival then
        if not secret then
            relation(p, if trahi then "trahi" else "rival_tue")
        end
        notifier(string.format("%s is dead.%s", Rules.affiche(p),
            if vengeur and not vengeur.secret then " Someone will want revenge." elseif secret then " Their crew does not know yet: get rid of the body." else ""), p)
        if trahi or acheve then
            changer_profil(ped, if trahi then Rules.PROFIL.trahir else Rules.PROFIL.achever,
                if trahi then "trahi" else "achevé")
        end
    end
end

-- L'arme est donnée par l'inventaire du jeu, quelques images plus tard : on vérifie, puis on la met en main.
local function en_main(s: Suivi)
    if s.arme ~= nil and s.arme_etat == "ok" then
        appel("WEAPON::SET_CURRENT_PED_WEAPON", "h,u32,b,i32,b,b,i32->", s.h, s.arme, true, 0, false, false, 4)
    end
end

local function suivre_arme(s: Suivi)
    local a = s.arme
    if a == nil or s.arme_etat == "ok" or s.arme_etat == "rate" then
        return
    end
    if vrai("WEAPON::IS_PED_CARRYING_WEAPON", "h,u32->b", s.h, a)
        or vrai("WEAPON::HAS_PED_GOT_WEAPON", "h,u32,i32,b->b", s.h, a, 0, false) then
        s.arme_etat = "ok"
        local n = Rules.MUNITIONS[a]
        if n ~= nil then
            local ok, genre = appel("WEAPON::GET_PED_AMMO_TYPE_FROM_WEAPON", "h,u32->u32", s.h, a)
            if ok and type(genre) == "number" and genre ~= 0 then
                appel("WEAPON::SET_PED_AMMO_BY_TYPE", "h,u32,i32,u32->", s.h, genre, n, 0)
            end
        end
        en_main(s)
        log(string.format("arme : %s a son %s", s.role or "?", Rules.ARMES[a]))
    elseif etat.t - s.arme_t > 5 then
        s.arme_etat = "rate"
        log(string.format("arme : %s n'a pas reçu son %s", s.role or "?", Rules.ARMES[a]))
    elseif s.arme_etat == "" then
        local ok, pris = appel("VISE::_GIVE_ITEM_TO_PED", "h,u32,i32,i32->i32", s.h, a, 1, 2)
        if ok and pris == 1 then
            s.arme_etat = "demande"
        end
    end
end

-- Vous vous battez aux poings (ou à coups de crosse) : ça assomme, ça ne tue pas. Pas de balle récente, ni lame, ni voiture.
local MAINS_NUES = { [0xA2719263] = true, [0x5595784F] = true }
local function aux_poings(ped: string): boolean
    if etat.t - dernier_coup > 3 or etat.t - dernier_tir < 4 or vrai("PED::IS_PED_IN_ANY_VEHICLE", "h,b->b", ped, false) then
        return false
    end
    local ok, arme = appel("WEAPON::GET_SELECTED_PED_WEAPON", "h->u32", ped)
    if not ok or type(arme) ~= "number" then
        return false
    end
    return MAINS_NUES[arme] == true or vrai("WEAPON::_IS_WEAPON_NON_LETHAL", "u32->b", arme) or vrai("WEAPON::IS_WEAPON_A_GUN", "u32->b", arme)
end
local PLANCHER = 80 -- points de vie laissés à un rival que vous frappez aux poings

-- Une mesure de l'un des combattants ; décide s'il est mort, à terre, en fuite.
local function mesurer(s: Suivi, ped: string, x: number, y: number, z: number)
    if not existe(s.h) then
        -- Disparu de la carte : il s'en est sorti, sauf s'il se mourait.
        if s.mourant ~= nil then
            est_mort(s, ped)
        elseif s.allonge and not compte_pour_vous(s) then
            log("disparu encore à terre : il ne s'est pas échappé")
        else
            a_survecu(s)
        end
        s.fini = true
        return
    end
    if vrai("ENTITY::IS_ENTITY_DEAD", "h->b", s.h) then
        log(string.format("le jeu le dit mort, dernière santé %d, aux poings %s", s.sante, tostring(aux_poings(ped))))
        est_mort(s, ped)
        return
    end
    local ex, ey, ez = position(s.h)
    if ex ~= nil then
        s.dist = math.sqrt((ex - x) ^ 2 + (ey - y) ^ 2 + (ez - z) ^ 2)
    end
    local avant = s.sante
    s.sante = sante(s.h) or s.sante
    -- Le jeu ne dit plus toujours que le coup vient de vous (29/12 : à terre sous vos poings, jamais rendu). Sa santé qui baisse
    -- pendant que vous frappez, ou sa chute à portée de main, le disent aussi.
    if s.p ~= nil and s.pret and s.dist < 60 and etat.t - dernier_coup < 1.5
        and (s.sante < avant or s.rendu == nil and s.dist < 4 and a_terre(s.h)) then
        if s.sante < avant then
            s.baisse = etat.t
        end
        if not s.blesse then
            s.blesse = true
            log("blessé par vous : vu à sa santé")
        end
    end
    if s.sante < PLANCHER and s.pret and s.p ~= nil and s.epargne == nil and s.abattu == nil and compte_pour_vous(s) and aux_poings(ped) then
        if s.sante <= SANTE_A_TERRE then
            log(string.format("assommé aux poings, santé %d : il reste en vie", s.sante))
        end
        appel("ENTITY::SET_ENTITY_HEALTH", "h,i32,u64,u64,b,b->", s.h, PLANCHER, "0x0000000000000000", "0x0000000000000000", false, false)
        s.sante, s.mourant = PLANCHER, nil
    end
    suivre_arme(s)
    if not s.bourse then
        garnir(s)
    end
    s.blesse = s.blesse or vrai("ENTITY::HAS_ENTITY_BEEN_DAMAGED_BY_ENTITY", "h,h,b,b->b", s.h, ped, true, true)
    s.mordu = s.mordu or vrai("ENTITY::HAS_ENTITY_BEEN_DAMAGED_BY_ENTITY", "h,h,b,b->b", ped, s.h, true, true)
    if not s.pret then
        s.combat = etat.t
        return -- en route : ni fuite, ni défaite possibles
    end
    local rival = compte_pour_vous(s)
    s.allonge = allonge(s.h)
    if a_terre(s.h) and not (rival and s.sante <= SANTE_A_TERRE) then
        if s.sol == nil then
            s.sol = etat.t
            log(string.format("à terre : %s, santé %d", if s.p then Rules.affiche(s.p) else s.modele, s.sante))
        end
        s.mourant = nil
    else
        s.sol = nil
        if s.sante <= SANTE_A_TERRE then
            -- Le jeu laisse souvent un personnage tué à quelques points de vie sans le dire mort.
            s.mourant = s.mourant or etat.t
            if etat.t - (s.mourant :: number) > (if rival then 1 else 3) then
                if rival then
                    appel("ENTITY::SET_ENTITY_HEALTH", "h,i32,u64,u64,b,b->", s.h, 0, "0x0000000000000000", "0x0000000000000000", false, false)
                end
                est_mort(s, ped)
                return
            end
        else
            s.mourant = nil
            if s.rendu == nil and vrai("PED::IS_PED_IN_COMBAT", "h,h->b", s.h, ped) then
                s.combat = etat.t
                dernier_combat = etat.t
            end
        end
    end
    if s.epargne ~= nil then
        if etat.t - s.epargne > 600 or s.dist > 150 then -- suivi longtemps : vous pouvez encore le trahir
            s.fini = true
        end
    elseif s.role ~= nil and not s.venu and etat.t - s.combat < 60 then
        s.venu = s.dist < 40 -- descendu loin de vous : il n'est pas « parti », il arrive
    elseif s.allonge and not (rival and s.dist > 90) then
        -- Encore à terre : il ne s'est pas échappé. Un inconnu laissé là, loin, est oublié.
        if not rival and s.dist > 150 then
            s.fini = true
        end
    elseif s.mourant == nil and s.choix == nil and (s.dist > 90 or (etat.t - s.combat > 25 and s.dist > 25)) then
        a_survecu(s)
    end
    if (s.compte or s.choix ~= nil) and s.dist > 120 then
        s.fini = true
    end
end

local function chercher_combattants(ped: string)
    local vus: { [string]: string } = {}
    -- Au démarrage du mod en pleine partie, ceux que vous aviez déjà blessés appartiennent à une histoire terminée :
    -- les compter en ferait de faux nouveaux rivaux (« Evan », 22/12).
    local debut = anciens == nil
    local avant: { [string]: boolean } = anciens or {}
    anciens = avant
    for _, h in autour(ped) do
        if debut and vrai("ENTITY::HAS_ENTITY_BEEN_DAMAGED_BY_ENTITY", "h,h,b,b->b", h, ped, true, true) then
            avant[h] = true
        end
        local m = modeles[h] or modele(h) or ""
        vus[h] = m
        if suivis[h] == nil and not avant[h] and Rules.gang_de(m) ~= nil
            and (vrai("PED::IS_PED_IN_COMBAT", "h,h->b", h, ped)
                or vrai("ENTITY::HAS_ENTITY_BEEN_DAMAGED_BY_ENTITY", "h,h,b,b->b", h, ped, true, true))
            and not vrai("ENTITY::IS_ENTITY_DEAD", "h->b", h) and (sante(h) or 0) > SANTE_A_TERRE then
            local s, p = suivre(h, m), perdus[h]
            local sc = scene
            if p ~= nil and table.find(etat.gens, p) ~= nil
                and (sc == nil or sc.p ~= p or sc.chef ~= nil and (sc.chef :: Suivi).h == h) then
                s.p = p
                if dernier_recroise ~= h then
                    dernier_recroise = h
                    log("recroisé : " .. Rules.affiche(p))
                end
            end
        end
    end
    modeles = vus
end

-- Le fight club (signalé par fight_club_textes). Pendant un combat, les règles des rencontres ne s'appliquent pas : ni reddition,
-- ni « il s'est échappé ». On note seulement qui se bat contre vous : une fois battu, le jeu n'en garde plus la trace.
-- Un membre de gang battu peut devenir un rival ; vous ne l'apprendrez que par son texto.
local club_gagne, club_sur, club_perdu = false, false, false
local club_nom: string? = nil
local club_depuis: number? = nil -- une soirée au club est en cours : du premier combat annoncé à la sortie
local club_lieu: { x: number, y: number }? = nil
local CLUB_DUREE = 900
local boxeurs: { [string]: { m: string, quand: number, tenue: string? } } = {}
local function suivre_club(ped: string, x: number, y: number, z: number)
    local d = club_depuis
    if d == nil then
        club_gagne = false
        return
    end
    for _, h in autour(ped) do
        local ex, ey, ez = position(h)
        if ex ~= nil and math.sqrt((ex - x) ^ 2 + (ey - y) ^ 2 + (ez - z) ^ 2) < 15
            and (vrai("PED::IS_PED_IN_COMBAT", "h,h->b", h, ped)
                or vrai("ENTITY::HAS_ENTITY_BEEN_DAMAGED_BY_ENTITY", "h,h,b,b->b", h, ped, true, true)) then
            local b = boxeurs[h]
            if b == nil then
                boxeurs[h] = { m = modele(h) or "", quand = etat.t, tenue = Tenue.lire(h) }
            else
                b.quand = etat.t
            end
        end
    end
    club_lieu = club_lieu or { x = x, y = y }
    local lieu = club_lieu :: { x: number, y: number }
    local parti = etat.t - d >= CLUB_DUREE or (x - lieu.x) ^ 2 + (y - lieu.y) ^ 2 > 60 ^ 2
    if not club_gagne and not club_perdu and not parti then
        return
    end
    -- Fini : le dernier d'un gang à vous avoir tenu tête. Aucun boxeur ne compte ensuite comme une rencontre.
    local battu: string?, quand, combien = nil, -1, 0
    for h, b in boxeurs do
        combien += 1
        if Rules.gang_de(b.m) ~= nil then
            if b.quand > quand then
                battu, quand = h, b.quand
            end
            local s = suivis[h] or suivre(h, b.m)
            s.tenue = s.tenue or b.tenue
            s.compte, s.fini = true, true
        end
    end
    local gagne = club_gagne
    club_gagne, club_perdu = false, false
    if parti then
        club_depuis, club_lieu = nil, nil
    else
        club_depuis = etat.t -- le combat suivant (à quatre, par exemple) n'est pas toujours annoncé
    end
    table.clear(boxeurs)
    if not gagne then
        return
    elseif battu == nil then
        log(string.format("fight club gagné : personne d'un gang (%d adversaire(s) vu(s))", combien))
        return
    end
    local p = personne_de(suivis[battu])
    if p == nil then
        return
    end
    local oui = Rules.club(etat, p, club_sur, club_nom)
    log(string.format("fight club gagné contre %s (%s) : %s", Rules.affiche(p), p.gang,
        if oui then "nouveau rival, il vous écrira" else "pas de rival cette fois"))
    if oui then
        club_sur = false
    end
end

-- Vous êtes à terre : qui a gagné ?
local function defaite(ped: string)
    local vainqueur: Suivi? = nil
    local ok, source = appel("PED::GET_PED_SOURCE_OF_DEATH", "h->h", ped)
    if ok and entite(source) ~= nil then
        vainqueur = suivis[source :: string]
    end
    if vainqueur == nil then
        for _, s in suivis do
            if not s.fini and s.sol == nil and s.mourant == nil and s.mordu and etat.t - s.combat < 8
                and (vainqueur == nil or s.dist < (vainqueur :: Suivi).dist) then
                vainqueur = s
            end
        end
    end
    local p: Personne? = nil
    if vainqueur ~= nil then
        p = personne_de(vainqueur)
    end
    if p ~= nil then
        local r = Rules.gagne(etat, p)
        log(string.format("vous a battu : %s (%s), victoires %d, rang %d -> %s", Rules.affiche(p), p.gang,
            p.victoires, p.rang, r))
        notifier(if r == "naissance"
            then string.format("You have a new rival: %s. They took you down.", Rules.affiche(p))
            else string.format("%s took you down again.", Rules.affiche(p)), p)
    end
    local sc = scene
    if sc ~= nil and sc.p ~= p then
        Rules.reporter(etat, sc.p)
    end
    finir_scene("le joueur est à terre")
    for _, s in suivis do
        liberer_rendu(s)
    end
    suivis = {}
end

-- ---------------------------------------------------------------------------------------------
-- Embuscade
-- ---------------------------------------------------------------------------------------------
local function conduit(ped: string): boolean
    return vrai("PED::IS_PED_IN_ANY_VEHICLE", "h,b,b,b->b", ped, false, false, false)
end

local function occupe(ped: string): string?
    if vrai("CAMERA::IS_SCREEN_FADED_OUT", "->b") then
        return "écran noir"
    end
    local okr, etoiles = appel("PLAYER::GET_PLAYER_WANTED_LEVEL", "h->i32", ped)
    if okr and type(etoiles) == "number" and etoiles > 0 then
        return "recherché"
    end
    if conduit(ped) then
        local x, y, z = position(ped)
        if x == nil or not Voiture.sur_route(x, y, z) then
            return "en véhicule, hors de la route"
        end
        return if etat.t - dernier_combat < 20 then "déjà en combat" else nil -- il vous prendra en chasse
    end
    local oki, interieur = appel("INTERIOR::GET_INTERIOR_FROM_ENTITY", "h->i32", ped)
    if oki and type(interieur) == "number" and interieur ~= 0 then
        return "à l'intérieur"
    end
    if etat.t - dernier_combat < 20 then
        return "déjà en combat"
    end
    return nil
end

local derniere_mission: boolean? = nil
local function en_mission(): boolean
    local f = (vise :: any).gameui.mission_flag
    local ok, v = false, nil
    if type(f) == "function" then
        ok, v = pcall(f)
    end
    local m = ok and v == true
    if derniere_mission ~= m then
        derniere_mission = m
        log("mission en cours : " .. tostring(if ok then v else "illisible"))
    end
    return m
end

-- Un sol praticable à 30-45 m, hors de vue si possible.
local function endroit(x: number, y: number, z: number, essai: number): (number?, number, number)
    local a = math.random() * 2 * math.pi
    local r = 30 + math.random() * 15
    local sortie = buffer.create(16)
    if not vrai("PATH::GET_SAFE_COORD_FOR_PED", "v3,b,buf,i32->b", x + r * math.cos(a), y + r * math.sin(a), z, true,
        sortie, 0) then
        return nil, 0, 0
    end
    local px, py, pz = buffer.readf32(sortie, 0), buffer.readf32(sortie, 4), buffer.readf32(sortie, 8)
    local d = math.sqrt((px - x) ^ 2 + (py - y) ^ 2)
    if d < 22 or d > 65 or math.abs(pz - z) > 6 then
        return nil, 0, 0
    end
    if essai < 8 and vrai("CAMERA::IS_SPHERE_VISIBLE", "v3,f32->b", px, py, pz + 1, 1.5) then
        return nil, 0, 0
    end
    return px, py, pz
end

local function preparer(s: Suivi, p: Personne)
    local plus, precision = Rules.force(p)
    if s.role == "chef" then
        appel("PED::SET_PED_CAN_BE_INCAPACITATED", "h,b->", s.h, false) -- il se rend conscient, au lieu d'être mis K.O.
    end
    if s.role == "chef" and plus > 1 then
        local ok, max = appel("PED::GET_PED_MAX_HEALTH", "h->i32", s.h)
        if ok and type(max) == "number" and max > 0 and max < 2000 then
            local n = math.floor(max * plus)
            appel("PED::SET_PED_MAX_HEALTH", "h,i32->", s.h, n)
            appel("ENTITY::SET_ENTITY_HEALTH", "h,i32,u64,u64,b,b->", s.h, n, "0x0000000000000000",
                "0x0000000000000000", false, false)
        end
    end
    appel("PED::SET_PED_ACCURACY", "h,i32->", s.h, if s.role == "chef" then precision else 25)
    if s.role == "chef" then
        log(string.format("traits : %s ; faiblesse : %s ; santé x%.2f, précision %d, dégâts x%.2f, allure x%.2f",
            if #p.forces > 0 then table.concat(p.forces, ", ") else "aucun", p.faiblesse or "aucune", plus, precision,
            Rules.degats(p), Rules.allure(p)))
        if Rules.degats(p) ~= 1 then
            appel("PED::SET_PED_TO_PLAYER_WEAPON_DAMAGE_MODIFIER", "h,f32->", s.h, Rules.degats(p))
        end
    end
    appel("PED::SET_PED_COMBAT_ABILITY", "h,i32->", s.h, if p.rang >= 2 and s.role == "chef" then 2 else 1)
    s.arme, s.arme_t = Rules.arme(p, s.role == "chef"), etat.t
    if s.role == "chef" and p.caractere == "Hotheaded" then
        appel("PED::SET_PED_COMBAT_MOVEMENT", "h,i32->", s.h, 2) -- il avance sur vous au lieu de se couvrir
    end
end

local function commencer(p: Personne, delai: number, essai: boolean?)
    local n = Rules.equipe(p)
    local tout = essai == true and Rules.ESSAI_AUTO
    if tout then
        n = math.max(1, n)
    end
    local auto = tout or Rules.en_voiture(n)
    scene = {
        p = p, phase = "attente", depuis = etat.t, quand = etat.t + delai, essais = 0, attendus = n + 1, venus = 0,
        chef = nil, amis = {}, ordre = 0, en_vol = false,
        auto = auto, creation = nil, voiture = nil, echecs = 0, occupes = 0, arret = 0,
        rapproches = 0, but = {}, trace = 0,
        maison = nil, vu = 0, places = 0, poste = nil,
        essai = essai == true, pose = nil, sans_tenue = false,
    }
    etat.embuscade = etat.t
    log(string.format("retour prévu dans %d s : %s, rang %d, %d homme(s), %s", delai, Rules.affiche(p), p.rang,
        n + 1, if auto then "en voiture" else "à pied"))
end

-- Il prévient par texto, et vient 3 minutes après. Le compte s'arrête pendant une mission ou quand vous êtes à terre.
-- Sans le mod Contracts, il vient tout de suite et la notification l'annonce, comme avant.
local PREAVIS = 180.0 -- s
local avis: { p: Personne, reste: number, essai: boolean }? = nil
local function prevenir(p: Personne, delai: number, essai: boolean)
    local texte = Rules.texto(p)
    if texter(p, texte) then
        avis = { p = p, reste = PREAVIS, essai = essai }
        log(string.format("texto de %s, arrivée dans %d s : %s", Rules.affiche(p), PREAVIS, texte))
    else
        log("texto impossible : il vient sans prévenir")
        commencer(p, delai, essai)
    end
end

local function suivre_depit(dt: number)
    local d = depit
    if d == nil then
        return
    end
    d.reste -= dt
    if d.reste > 0 then
        return
    end
    depit = nil
    if d.p.paix or table.find(etat.gens, d.p) == nil then
        return
    end
    local texte = Rules.echappe(d.p)
    if texter(d.p, texte) then
        log(string.format("texto de %s, échappé : %s", Rules.affiche(d.p), texte))
    else
        notifier(string.format("You lost %s. For now.", Rules.affiche(d.p)))
    end
end

local function suivre_avis(dt: number)
    local a = avis
    if a == nil then
        return
    end
    a.reste -= dt
    if a.p.paix or table.find(etat.gens, a.p) == nil then
        avis = nil
        log("texto sans suite : ce n'est plus un ennemi")
        return
    end
    -- Vous vous battez déjà avec lui : le rendez-vous a eu lieu.
    local la = scene ~= nil and scene.p == a.p and scene.phase == "combat"
    for _, s in suivis do
        la = la or s.p == a.p and s.role == nil and not s.fini
    end
    if la then
        avis = nil
        Rules.reporter(etat, a.p)
        log("texto sans suite : vous l'avez déjà trouvé")
    elseif a.reste <= 0 and scene == nil then
        avis = nil
        commencer(a.p, 0, a.essai)
        if scene ~= nil then
            scene.texto = true
        end
    end
end

-- Vous approchez de son repaire : il y est, avec ses hommes, et ne vous attend pas.
local function visiter(p: Personne, d: Rules.Repaire)
    local n = Rules.garde(p)
    scene = {
        p = p, phase = "visite", depuis = etat.t, quand = etat.t, essais = 0, attendus = n + 1, venus = 0,
        chef = nil, amis = {}, ordre = 0, en_vol = false,
        auto = false, creation = nil, voiture = nil, echecs = 0, occupes = 0, arret = 0,
        rapproches = 0, but = {}, trace = 0,
        maison = d, vu = 0, places = 0, poste = nil,
        essai = false, pose = nil, sans_tenue = false,
    }
    log(string.format("vous approchez de %s : %s y est, rang %d, %s, %d homme(s)", d.nom, Rules.affiche(p), p.rang,
        p.caractere, n + 1))
end

-- Un sol praticable près du repaire, hors de votre vue.
-- D'abord sur un trottoir, une fois sur deux ; sinon tout sol praticable (un port n'a pas de trottoir). La recherche
-- s'élargit peu à peu. Sans place : la raison.
local function place_chez_lui(d: Rules.Repaire, x: number, y: number, essai: number): (number?, number, number, string?)
    local a, r = math.random() * 2 * math.pi, math.random() * (15 + math.min(essai, 40))
    local sortie = buffer.create(16)
    if not vrai("PATH::GET_SAFE_COORD_FOR_PED", "v3,b,buf,i32->b", d.x + r * math.cos(a), d.y + r * math.sin(a), d.z,
        essai % 2 == 1, sortie, 0) then
        return nil, 0, 0, "sol"
    end
    local px, py, pz = buffer.readf32(sortie, 0), buffer.readf32(sortie, 4), buffer.readf32(sortie, 8)
    local loin = (px - x) ^ 2 + (py - y) ^ 2
    if (px - d.x) ^ 2 + (py - d.y) ^ 2 > 70 ^ 2 or math.abs(pz - d.z) > 10 then
        return nil, 0, 0, "écart"
    elseif loin < 30 ^ 2 then
        return nil, 0, 0, "près"
    end
    -- Jamais dans un bâtiment : certains n'ont pas d'entrée, et le rival y restait enfermé (Nova Auto Junkyard, 29/12).
    local oki, piece = appel("INTERIOR::GET_INTERIOR_AT_COORDS", "v3->i32", px, py, pz + 1)
    if oki and type(piece) == "number" and piece ~= 0 and piece ~= -1 then
        return nil, 0, 0, "intérieur"
    end
    if not (essai > 20 and loin > 70 ^ 2) and vrai("CAMERA::IS_SPHERE_VISIBLE", "v3,f32->b", px, py, pz + 1, 2) then
        return nil, 0, 0, "vue"
    end
    return px, py, pz, nil
end

local function interieur(h: string): boolean
    local ok, i = appel("INTERIOR::GET_INTERIOR_FROM_ENTITY", "h->i32", h)
    return ok and type(i) == "number" and i ~= 0 and i ~= -1
end

-- Les hommes de son gang que le jeu a placés là, hors de votre vue : le rival prendra la place de l'un d'eux.
-- Réputé : à l'intérieur, au plus près du centre. Sinon : dehors.
type Poste = { h: string, x: number, y: number, z: number, dedans: boolean, note: number }
local function postes(sc: Scene, d: Rules.Repaire, ped: string): ({ Poste }, number)
    local l: { Poste } = {}
    local total = 0
    local chef = Rules.dedans(sc.p)
    for _, h in autour(ped) do
        if suivis[h] == nil and Rules.gang_de(modele(h) or "") == sc.p.gang
            and not vrai("ENTITY::IS_ENTITY_DEAD", "h->b", h) and (sante(h) or 0) > SANTE_A_TERRE
            and not vrai("PED::IS_PED_IN_ANY_VEHICLE", "h,b,b,b->b", h, false, false, false)
            and not vrai("PED::IS_PED_IN_COMBAT", "h,h->b", h, ped) then
            local hx, hy, hz = position(h)
            local jx, jy = position(ped)
            if hx ~= nil and jx ~= nil and (hx - d.x) ^ 2 + (hy - d.y) ^ 2 < 90 ^ 2 then
                total += 1
                local vu = vrai("CAMERA::IS_SPHERE_VISIBLE", "v3,f32->b", hx, hy, hz, 1.5)
                    and vrai("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY", "h,h,b,b->b", h, ped, true, true)
                if not vu and (hx - jx) ^ 2 + (hy - jy) ^ 2 > 20 ^ 2 then
                    local dedans = interieur(h)
                    local centre = math.sqrt((hx - d.x) ^ 2 + (hy - d.y) ^ 2)
                    table.insert(l, { h = h, x = hx, y = hy, z = hz, dedans = dedans,
                        note = (if dedans == chef then 1000 else 0) - (if chef then centre else 0) + math.random() * 5 })
                end
            end
        end
    end
    table.sort(l, function(a, b)
        return a.note > b.note
    end)
    return l, total
end

local function faire_venir(sc: Scene, px: number, py: number, pz: number, x: number, y: number, cap: number?)
    local chef = sc.chef == nil
    local m = if chef then sc.p.modele else Rules.modele_ami(sc.p)
    sc.en_vol = true
    troupe:spawn_async({
        model = m, x = px, y = py, z = pz, heading = cap or math.atan2(-(x - px), y - py), timeout_ms = 8000,
        behavior = "none",
    }, function(h: string?, err: string?)
        sc.en_vol = false
        if scene ~= sc then
            return -- la rencontre est finie entre-temps ; finir_scene ou le directeur s'en charge
        end
        if h == nil then
            log("arrivée impossible : " .. tostring(err))
            sc.attendus = if chef then 0 else sc.attendus - 1
            return
        end
        local s = suivre(h, string.upper(m))
        s.role = if chef then "chef" else "ami"
        sc.venus += 1
        if chef then
            s.p = sc.p
            sc.chef = s
            nommer(h, sc.p, false)
            if sc.p.tenue ~= nil and not sc.sans_tenue then
                sc.pose = Tenue.poser(h, sc.p.tenue, log)
            elseif sc.p.tenue == nil then
                sc.p.tenue = s.tenue -- pas encore connue : celle-ci devient la sienne
            end
        else
            table.insert(sc.amis, s)
        end
        s.pret = false
        preparer(s, sc.p)
    end)
end

local function attaquer(s: Suivi, ped: string)
    if not s.fini and s.epargne == nil and s.rendu == nil and s.fuite == nil and s.sol == nil and s.mourant == nil and existe(s.h)
        and not vrai("PED::IS_PED_IN_COMBAT", "h,h->b", s.h, ped) then
        NpcDirector.set_combat_target(s.h, ped)
    end
end

local lieu: { number } = {}

local function equipage(sc: Scene): { Suivi }
    local l = table.clone(sc.amis)
    if sc.chef ~= nil then
        table.insert(l, 1, sc.chef)
    end
    return l
end

-- Une seule annonce par rencontre : qui c'est, et pourquoi. Le reste est sur sa fiche, sur la carte.
local function annoncer(sc: Scene, quoi: string)
    if sc.annonce then
        return
    end
    sc.annonce = true
    sc.p.secret = nil -- il est devant vous
    if sc.texto then
        log("arrivée sans notification : le texto l'a annoncée")
        return
    end
    local pourquoi = Rules.bilan(sc.p)
    notifier(Rules.affiche(sc.p) .. " " .. quoi .. (if pourquoi == "" then "" else " " .. pourquoi))
end

local function engager(sc: Scene, ped: string)
    sc.phase, sc.depuis, sc.ordre = "combat", etat.t, etat.t
    log(string.format("%s est là, avec %d homme(s)", Rules.affiche(sc.p), #sc.amis))
    if sc.maison ~= nil then
        etat.embuscade = etat.t
    end
    annoncer(sc, if sc.maison ~= nil then "is here, and they've seen you." else "has come looking for you.")
    for _, s in equipage(sc) do
        s.pret, s.combat = true, etat.t
        en_main(s)
        attaquer(s, ped)
    end
end

-- Destination : la route la plus proche de vous. L'ordre n'est redonné que si vous avez bougé ou si la voiture est
-- arrêtée : le répéter sans cesse remet la conduite du jeu à zéro.
local function aller(sc: Scene, x: number, y: number, z: number)
    local bx, by, bz = Voiture.pres(x, y, z)
    sc.but = { bx, by, bz, x, y }
    sc.ordre = etat.t
    Voiture.conduire(sc.voiture :: string, bx, by, bz, 16)
end

-- Une route où la voiture, dans le sens de la circulation, part vers vous et non à l'opposé.
local function route_vers(x: number, y: number, z: number, dmin: number, dmax: number): (number?, number, number, number)
    local rx: number?, ry, rz, cap = nil, 0, 0, 0
    for _ = 1, 8 do
        local ax, ay, az, c = Voiture.route(x, y, z, dmin, dmax)
        if ax ~= nil then
            rx, ry, rz, cap = ax, ay, az, c
            if -math.sin(c) * (x - ax) + math.cos(c) * (y - ay) > 0 then
                break
            end
        end
    end
    return rx, ry, rz, cap
end

-- Bloquée ou distancée : tant que vous ne pouvez pas la voir, elle repart d'une route plus proche.
local function rapprocher(sc: Scene, x: number, y: number, z: number, d: number): boolean
    if sc.rapproches >= (if sc.chasse ~= nil then 8 else 4) then
        return false
    end
    local v = sc.voiture :: string
    local vx, vy, vz = position(v)
    if vx == nil or not (sc.essai and d > 60) and vrai("CAMERA::IS_SPHERE_VISIBLE", "v3,f32->b", vx, vy, vz, 4) then
        return false
    end
    for _ = 1, 8 do
        local rx, ry, rz, cap = route_vers(x, y, z, if sc.essai then 30 else 45, if sc.essai then 55 else 80)
        if rx ~= nil and not vrai("CAMERA::IS_SPHERE_VISIBLE", "v3,f32->b", rx, ry, rz, 4)
            and Voiture.libre(v, rx, ry, rz) then
            sc.rapproches += 1
            Voiture.poser(v, rx, ry, rz, cap)
            aller(sc, x, y, z)
            sc.arret, sc.depuis = etat.t, etat.t
            log(string.format("voiture rapprochée (%d m, essai %d)", d, sc.rapproches))
            return true
        end
    end
    return false
end

-- Le conducteur est un de ses hommes s'il en a : lui est à côté.
local function embarquer(sc: Scene, x: number, y: number, z: number)
    local v = sc.voiture :: string
    local l = equipage(sc)
    if #l > 1 then
        l[1], l[2] = l[2], l[1]
    end
    sc.pilote = l[1]
    for i, s in l do
        Voiture.monter(v, s.h, i - 2)
        Voiture.rester(s.h, true)
    end
    Voiture.demarrer(v)
    aller(sc, x, y, z)
    sc.phase, sc.depuis, sc.arret = "route", etat.t, etat.t
    log(string.format("en route : %d homme(s) à bord", #l))
end

local function descendre(sc: Scene, d: number)
    log(string.format("ils descendent à %d m", d))
    for _, s in equipage(sc) do
        Voiture.rester(s.h, false)
        Voiture.descendre(sc.voiture :: string, s.h)
    end
    sc.phase, sc.depuis = "descente", etat.t
end

-- Vous conduisez : ils vous prennent en chasse, et tirent s'ils sont armés. Arrêtez-vous, ils descendent.
local SEMER = 350 -- m
local DUREE_CHASSE = 150 -- s
local function poursuivre(sc: Scene, ped: string, x: number, y: number, z: number, d: number)
    local v, pilote = sc.voiture :: string, sc.pilote :: Suivi
    if sc.chasse == nil then
        sc.chasse, sc.ordre = etat.t, -1e6
        log(string.format("poursuite : vous conduisez, ils sont à %d m", d))
    end
    sc.freine = nil
    -- Êtes-vous arrêté ? Mesuré d'une fois sur l'autre.
    local avant, passe = sc.jt, etat.t - (sc.jt or etat.t)
    local bouge = if avant ~= nil and passe > 0
        then math.sqrt((x - (sc.jx :: number)) ^ 2 + (y - (sc.jy :: number)) ^ 2) / passe else 99
    sc.jx, sc.jy, sc.jt = x, y, etat.t
    sc.immobile = if bouge < 2 then sc.immobile or etat.t else nil

    if d < 70 then
        annoncer(sc, "is on your tail.")
    end
    if pilote.fini and d < 90 or sc.immobile ~= nil and etat.t - sc.immobile > 2 and d < 30 then
        descendre(sc, d)
        return
    end
    local arretee = etat.t - sc.arret
    if d > SEMER or etat.t - (sc.chasse :: number) > DUREE_CHASSE or arretee > 25 or pilote.fini then
        if sc.annonce then
            echapper(sc.p)
        end
        abandonner("semé")
        return
    end
    -- Distancés ou bloqués, et hors de votre vue : ils reprennent d'une route plus proche, déjà lancés.
    if (d > 130 or arretee > 6 and d > 30) and rapprocher(sc, x, y, z, d) then
        Voiture.elan(v, 14)
        sc.ordre = -1e6
    end
    if etat.t - sc.ordre >= (if arretee > 3 then 4 else 20) then
        sc.ordre = etat.t
        Voiture.poursuivre(pilote.h, ped)
    end
    if d < 60 then
        for _, s in equipage(sc) do
            if s ~= pilote and s.arme ~= nil and Rules.MUNITIONS[s.arme] ~= nil and s.arme_etat == "ok" then
                attaquer(s, ped) -- le jeu les fait tirer par la fenêtre
            end
        end
    end
end

local function rouler(sc: Scene, ped: string, x: number, y: number, z: number)
    local v = sc.voiture :: string
    local chef = sc.chef :: Suivi
    if chef.fini then
        abandonner("le rival est mort en route")
        return
    end
    local vx, vy, vz = position(v)
    if vx == nil then
        abandonner("voiture perdue")
        return
    end
    local d = math.sqrt((vx - x) ^ 2 + (vy - y) ^ 2 + (vz - z) ^ 2)
    local vite = Voiture.vitesse(v)
    if vite > 1.5 then
        sc.arret = etat.t
    end
    if etat.t - sc.trace >= 5 then
        sc.trace = etat.t
        log(string.format("voiture : %d m, %.0f km/h", d, vite * 3.6))
    end
    if conduit(ped) then
        poursuivre(sc, ped, x, y, z, d)
        return
    elseif sc.chasse ~= nil and sc.freine == nil then
        -- Vous êtes descendu : ils viennent s'arrêter près de vous.
        sc.freine, sc.depuis, sc.arret = etat.t, etat.t, etat.t
        aller(sc, x, y, z)
        if d > 22 then
            return
        end
    end
    if sc.freine ~= nil and d < 60 and vite > 8 and etat.t - (sc.freine :: number) < 5 then
        return -- on ne saute pas en marche
    end
    local touche = false
    for _, s in equipage(sc) do
        touche = touche or s.blesse
    end
    local arretee = etat.t - sc.arret
    local but = sc.but
    local arrivee = (vx - but[1]) ^ 2 + (vy - but[2]) ^ 2 < 144 and vite < 3
    -- Venue demandée au menu : pas de longue attente : au bout de 12 s, ils finissent à pied s'ils sont assez près.
    local presse = sc.essai and etat.t - sc.depuis > 12
    if d < 22 or touche or ((arrivee or presse) and d < 60) then
        descendre(sc, d)
        return
    elseif arretee > (if sc.essai then 3 else 6) or etat.t - sc.depuis > 45 or presse or d > (if sc.essai then 90 else 160) then
        if rapprocher(sc, x, y, z, d) then
            return
        elseif d > (if sc.essai then 60 else 85) then
            if etat.t - sc.ordre >= 4 then
                aller(sc, x, y, z)
            end
            if arretee > 15 or etat.t - sc.depuis > 90 or d > 350 then
                if sc.texto then
                    echapper(sc.p) -- prévenu, vous n'êtes pas resté
                end
                abandonner("vous êtes trop loin")
            end
            return
        end
        descendre(sc, d)
        return
    else
        if (x - but[4]) ^ 2 + (y - but[5]) ^ 2 > 225 and etat.t - sc.ordre >= 3 or arretee > 3 and etat.t - sc.ordre >= 4 then
            aller(sc, x, y, z)
        end
    end
end

-- Chez lui : ils vont et viennent sur place, par une tâche du jeu, jusqu'à ce qu'ils vous voient ou que vous frappiez.
local function flaner(sc: Scene, s: Suivi)
    NpcDirector.set_ambient_wander(s.h, { x = lieu[1], y = lieu[2], z = lieu[3],
        radius = if sc.poste ~= nil and sc.poste.dedans then 4 else 7, min_length = 1, time_between_walks = 8 })
end

local function garder(sc: Scene)
    sc.phase, sc.depuis = "garde", etat.t
    for _, s in equipage(sc) do
        local poste = if s == sc.chef then sc.poste else nil
        if poste ~= nil and poste.activite then
            -- L'activité que l'autre faisait là (assis, adossé, au travail…) est libre : le jeu la lui donne.
            appel("TASK::TASK_USE_NEAREST_SCENARIO_TO_COORD_WARP", "h,v3,f32,i32,b,b,b,b->", s.h, lieu[1], lieu[2],
                lieu[3], 2.5, -1, false, true, false, false)
        else
            flaner(sc, s)
        end
    end
    log(string.format("%s est chez lui, avec %d homme(s)", Rules.affiche(sc.p), #sc.amis))
end

-- Devant lui (±60°), sans rien entre vous ; à moins de 1 m, il vous sent. De dos, on peut donc lui faire les poches.
local function voit(s: Suivi, ped: string, portee: number): boolean
    if s.fini or s.dist > portee then
        return false
    end
    local x, y = position(s.h)
    local jx, jy = position(ped)
    local ok, cap = appel("ENTITY::GET_ENTITY_HEADING", "h->f32", s.h) -- radians
    if x ~= nil and jx ~= nil and ok and type(cap) == "number" and s.dist > 1 then
        local dx, dy = jx - x, jy - y
        if (-math.sin(cap) * dx + math.cos(cap) * dy) / math.max(math.sqrt(dx * dx + dy * dy), 0.01) < 0.5 then
            return false
        end
    end
    local okl, degage = appel("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY", "h,h,b,b->b", s.h, ped, true, true)
    return not (okl and degage == false)
end

-- Enfermé dans un endroit sans entrée : vous tournez autour et rien ne le montre jamais. Lui et ses hommes sont remis dehors, hors de votre vue.
local ENFERME = 25 -- s à moins de 30 m sans la moindre vue sur lui
local function ressortir(sc: Scene, ped: string): boolean
    local c, m = sc.chef, sc.maison
    if c == nil or m == nil or c.fini or (sc.sorties or 0) >= 3 then
        return false
    end
    if vrai("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY", "h,h,b,b->b", ped, c.h, true, true) then
        sc.cherche = -1e6 -- vu une fois : on peut l'atteindre
    elseif c.dist < 30 then
        sc.cherche = (sc.cherche or 0) + 1
    end
    if (sc.cherche or 0) < ENFERME then
        return false
    end
    local x, y = position(ped)
    if x == nil then
        return false
    end
    sc.places += 1
    local px, py, pz = place_chez_lui(m, x, y, sc.places)
    if px == nil then
        return false -- on réessaie à la seconde suivante
    end
    sc.cherche, sc.sorties, sc.poste = 0, (sc.sorties or 0) + 1, nil
    lieu = { px, py, pz }
    for i, s in equipage(sc) do
        if not s.fini and existe(s.h) then
            NpcDirector.clear_tasks(s.h)
            appel("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", s.h, px + (i - 1) * 1.2, py, pz + 1, false, false, false, 0.0)
            flaner(sc, s)
        end
    end
    log("introuvable chez lui : remis dehors avec ses hommes")
    return true
end

local function surveiller(sc: Scene, ped: string)
    local alerte = false
    local pres = 1e6
    for _, s in equipage(sc) do
        alerte = alerte or s.blesse or s.fini or vrai("PED::IS_PED_IN_COMBAT", "h,h->b", s.h, ped)
        pres = math.min(pres, s.dist)
    end
    alerte = alerte or etat.t - dernier_coup < 1.5 and pres < 50
    -- Un des hommes du jeu, sur place, se bat déjà contre vous.
    for _, s in suivis do
        if s.role == nil and not s.fini and etat.t - s.combat < 1.5 and s.dist < 60 and pres < 60
            and vrai("PED::IS_PED_IN_COMBAT", "h,h->b", s.h, ped) then
            alerte = true
        end
    end
    local poste, chef = sc.poste, sc.chef
    if poste ~= nil and poste.activite and chef ~= nil and not chef.fini and etat.t - sc.depuis > 6 then
        if not vrai("PED::IS_PED_USING_ANY_SCENARIO", "h,b->b", chef.h, false) then
            log("activité refusée ou finie : il va et vient")
            flaner(sc, chef)
        end
        poste.activite = false -- vérifié une fois
    end
    if pres < Rules.regard(sc.p) and not vrai("PED::IS_PED_IN_ANY_VEHICLE", "h,b,b,b->b", ped, false, false, false) then
        for _, s in equipage(sc) do
            if voit(s, ped, Rules.regard(sc.p)) then
                sc.vu += 1
                break
            end
        end
    else
        sc.vu = 0
    end
    if ressortir(sc, ped) then
        return
    end
    if (sc.chef :: Suivi).fini then
        -- Abattu avant d'avoir rien vu : ses hommes, eux, réagissent.
        sc.phase, sc.depuis, sc.ordre = "combat", etat.t, etat.t
        for _, a in sc.amis do
            a.pret, a.combat = true, etat.t
            en_main(a)
            attaquer(a, ped)
        end
    elseif alerte or sc.vu >= 2 then
        engager(sc, ped)
    end
end

-- Vous êtes reparti sans vous battre : ils disparaissent, et seront là la prochaine fois.
local function quitter(sc: Scene, raison: string)
    for _, h in troupe:peds() do
        troupe:delete(h)
        suivis[h] = nil
    end
    prochaine_visite = etat.t + 20
    finir_scene(raison)
end

-- Le prudent n'attend pas d'être à bout : blessé, il file. À vous de le rattraper.
local function suivre_prudent(ped: string)
    local sc = scene
    local s = if sc ~= nil and sc.phase == "combat" then sc.chef else nil
    if s == nil or s.fini or s.rendu ~= nil or s.epargne ~= nil or s.sol ~= nil or s.mourant ~= nil or not s.blesse then
        return
    end
    local p = s.p :: Personne
    local seuil = Rules.seuil_fuite(p)
    if s.fuite == nil then
        local ok, max = appel("PED::GET_PED_MAX_HEALTH", "h->i32", s.h)
        if seuil == nil or not ok or type(max) ~= "number" or s.sante >= max * seuil then
            return
        end
        s.fuite = -1e6
        log(string.format("prend la fuite : %s, santé %d", Rules.affiche(p), s.sante))
        notifier(string.format("%s is running. Don't let them get away.", Rules.affiche(p)), p)
    end
    if etat.t - (s.fuite :: number) > 6 then -- redonné de temps en temps : le jeu peut le ramener au combat
        s.fuite = etat.t
        NpcDirector.clear_tasks(s.h)
        NpcDirector.set_flee_from_player(s.h, ped)
    end
end

-- Les plus réputés ont des grenades. On la lui met en main, à bonne distance et sans ses hommes autour de vous : c'est le
-- combat du jeu qui la lance. Il reprend ensuite son arme.
local function suivre_grenades(sc: Scene, ped: string)
    local s = sc.chef :: Suivi
    local p = sc.p
    if Rules.grenades(p) == 0 or s.arme_etat ~= "ok" or s.fini or s.rendu ~= nil or s.epargne ~= nil or s.fuite ~= nil
        or s.sol ~= nil or s.mourant ~= nil then
        return
    end
    if s.grenades == nil then
        s.grenades, s.grenade_t = Rules.grenades(p), etat.t
        local ok, pris = appel("VISE::_GIVE_ITEM_TO_PED", "h,u32,i32,i32->i32", s.h, Rules.GRENADE, Rules.grenades(p), 2)
        log("grenades : " .. (if ok and pris == 1 then "données" else "refusées (" .. tostring(pris) .. ")"))
        if not ok or pris ~= 1 then
            s.grenades = 0
        end
    elseif s.grenade_main then
        if etat.t - s.grenade_t >= 5 or s.dist < 10 then
            s.grenade_main, s.grenade_t = false, etat.t
            en_main(s)
        end
    elseif (s.grenades :: number) > 0 and etat.t - s.grenade_t > 12 and s.dist > 14 and s.dist < 35 and not conduit(ped)
        and vrai("WEAPON::IS_PED_CARRYING_WEAPON", "h,u32->b", s.h, Rules.GRENADE)
        and vrai("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY", "h,h,b,b->b", s.h, ped, true, true) then
        for _, a in sc.amis do
            if not a.fini and a.dist < 9 then
                return
            end
        end
        s.grenades = (s.grenades :: number) - 1
        s.grenade_main, s.grenade_t = true, etat.t
        appel("WEAPON::SET_CURRENT_PED_WEAPON", "h,u32,b,i32,b,b,i32->", s.h, Rules.GRENADE, true, 0, false, false, 4)
        log(string.format("grenade en main, à %d m", s.dist))
    end
end

-- Rapide ou lent : le jeu oublie ce réglage à chaque image.
local function tenir_allure()
    local s = if scene ~= nil and scene.phase == "combat" then scene.chef else nil
    if s ~= nil and not s.fini and s.rendu == nil and s.epargne == nil and s.p ~= nil and Rules.allure(s.p) ~= 1
        and existe(s.h) then
        appel("PED::SET_PED_MOVE_RATE_OVERRIDE", "h,f32->", s.h, Rules.allure(s.p))
    end
end

local chrono_scene = 0.0
local function suivre_scene(dt: number, ped: string, x: number, y: number, z: number)
    local sc = scene
    if sc == nil then
        return
    end
    local pose, c = sc.pose, sc.chef
    if pose ~= nil and (c == nil or not existe(c.h)) then
        pose.annuler()
        sc.pose = nil
    elseif pose ~= nil and c ~= nil then
        local r = pose.avancer(dt)
        if r ~= nil then
            sc.pose = nil
            if r == "rate" and sc.phase == "arrivee" and existe(c.h) then
                -- Mal habillé, et encore hors de vue : on le remplace, sans toucher à son apparence cette fois.
                troupe:delete(c.h)
                suivis[c.h] = nil
                sc.chef, sc.sans_tenue, sc.depuis = nil, true, etat.t
                sc.venus -= 1
            end
        end
    end
    if sc.creation ~= nil then
        local v = sc.creation.avancer(dt)
        if v == false then
            if sc.creation.occupee and sc.occupes < 12 then
                sc.occupes += 1 -- simple question de place : on cherche ailleurs
            else
                sc.echecs += 1
                sc.essais = 0
            end
            sc.creation = nil
            sc.auto = sc.echecs < 3
            sc.phase = "attente"
        elseif v ~= nil then
            sc.creation, sc.voiture = nil, v
            sc.phase, sc.depuis = "arrivee", etat.t
            faire_venir(sc, lieu[1], lieu[2], lieu[3], x, y)
        end
        return
    end
    chrono_scene += dt
    if chrono_scene < 1 then
        return
    end
    chrono_scene = 0
    local d = sc.maison
    if d ~= nil and sc.phase ~= "combat" then
        if (d.x - x) ^ 2 + (d.y - y) ^ 2 > 230 ^ 2 then
            quitter(sc, "vous vous éloignez de son repaire")
            return
        elseif sc.phase == "visite" then
            sc.essais += 1
            local l, total = postes(sc, d, ped)
            local loin = math.sqrt((d.x - x) ^ 2 + (d.y - y) ^ 2)
            local presse = loin < 80 or sc.essais > 20
            local q = l[1]
            if q ~= nil and (q.dedans == Rules.dedans(sc.p) or presse) then
                local activite = vrai("PED::IS_PED_USING_ANY_SCENARIO", "h,b->b", q.h, false)
                local okc, cap = appel("ENTITY::GET_ENTITY_HEADING", "h->f32", q.h)
                local parti = troupe:delete(q.h)
                log(string.format("prend la place d'un homme du gang : %s, %s, %d sur place%s",
                    if q.dedans then "à l'intérieur" else "dehors", if activite then "occupé" else "debout", total,
                    if parti then "" else " (l'autre reste)"))
                sc.poste = { activite = activite and parti, dedans = q.dedans }
                -- Les hommes déjà là sont les siens : on n'en ajoute que s'il en manque.
                sc.attendus = 1 + math.max(0, sc.attendus - 1 - math.max(0, total - 1))
                lieu = { q.x, q.y, q.z }
                sc.phase, sc.depuis = "arrivee", etat.t
                faire_venir(sc, q.x + (if parti then 0 else 1), q.y, q.z, x, y, if okc and type(cap) == "number" then cap else nil)
                return
            end
            if not presse then
                return -- le jeu n'a peut-être pas encore peuplé l'endroit
            end
            sc.places += 1
            local px, py, pz, refus = place_chez_lui(d, x, y, sc.places)
            if refus ~= nil then
                sc.refus = sc.refus or {}
                sc.refus[refus] = (sc.refus[refus] or 0) + 1
            end
            if px ~= nil then
                lieu = { px, py, pz }
                sc.phase, sc.depuis = "arrivee", etat.t
                faire_venir(sc, px, py, pz, x, y)
            elseif sc.places >= 40 then
                local l = {}
                for k, n in sc.refus or {} do
                    table.insert(l, k .. " " .. n)
                end
                quitter(sc, "pas de place à son repaire (" .. table.concat(l, ", ") .. ")")
                prochaine_visite = etat.t + 30
            end
            return
        elseif sc.phase == "garde" then
            surveiller(sc, ped)
            return
        end
    end
    if sc.phase == "attente" then
        if etat.t < sc.quand then
            return
        end
        if etat.t - sc.quand > 900 then
            abandonner("jamais le bon moment")
            return
        end
        if occupe(ped) ~= nil then
            return
        end
        sc.essais += 1
        if conduit(ped) and not sc.auto then
            if sc.echecs >= 3 then
                return -- pas de voiture possible : ils attendent que vous soyez à pied
            end
            sc.auto = true
        end
        if sc.auto then
            local rx, ry, rz, cap = route_vers(x, y, z, if sc.essai then 40 else 70, if sc.essai then 70 else 120)
            if rx ~= nil and (sc.essais > (if sc.essai then 4 else 8) or not vrai("CAMERA::IS_SPHERE_VISIBLE", "v3,f32->b", rx, ry, rz + 1, 3.0)) then
                sc.creation = Voiture.creer(Rules.voiture(sc.p, sc.echecs), sc.attendus, rx, ry, rz, cap, log)
                lieu = { rx + 3 * math.cos(cap), ry + 3 * math.sin(cap), rz }
                sc.phase, sc.depuis = "voiture", etat.t
            elseif sc.essais >= 30 then
                sc.auto, sc.essais, sc.echecs = false, 0, 3
                log("pas de route pour la voiture : à pied")
            end
            return
        end
        local px, py, pz = endroit(x, y, z, sc.essais)
        if px == nil then
            if sc.essais % 20 == 0 then
                log("pas de place pour arriver ici")
            end
            return
        end
        lieu = { px, py, pz }
        sc.phase, sc.depuis = "arrivee", etat.t
        faire_venir(sc, px, py, pz, x, y)
    elseif sc.phase == "arrivee" then
        if sc.chef ~= nil and sc.chef.fini then
            abandonner("le rival a disparu en route")
            return
        end
        if sc.attendus == 0 then
            abandonner("le rival n'a pas pu apparaître")
        elseif sc.pose ~= nil then
            return -- il s'habille
        elseif sc.venus < sc.attendus and etat.t - sc.depuis < 25 then
            if not sc.en_vol then
                local k = sc.venus
                faire_venir(sc, lieu[1] + (if k == 1 then 1.5 elseif k == 2 then -1.5 else 0), lieu[2] + (if k == 3 then 3 else 1.5), lieu[3], x, y)
            end
        elseif sc.chef ~= nil then
            if sc.voiture ~= nil then
                embarquer(sc, x, y, z)
                return
            end
            if sc.maison ~= nil then
                garder(sc)
                return
            end
            engager(sc, ped)
        end
    elseif sc.phase == "route" then
        rouler(sc, ped, x, y, z)
    elseif sc.phase == "descente" then
        local dehors = true
        for _, s in equipage(sc) do
            dehors = dehors and (s.fini or not Voiture.a_bord(s.h))
        end
        if dehors or etat.t - sc.depuis > 6 then
            engager(sc, ped)
        end
    else
        local chef = sc.chef :: Suivi
        if chef.fini or chef.compte or chef.epargne ~= nil or chef.choix ~= nil then
            if etat.t - sc.depuis > 5 and (chef.fini or chef.compte or chef.dist > 60
                or chef.epargne ~= nil and etat.t - (chef.epargne :: number) > 30) then
                finir_scene("le rival est fixé")
            end
            return
        end
        if etat.t - sc.depuis > 300 and chef.rendu == nil then
            abandonner("trop long")
            return
        end
        suivre_grenades(sc, ped)
        if etat.t - sc.ordre >= 5 then
            sc.ordre = etat.t
            attaquer(chef, ped)
            for _, a in sc.amis do
                attaquer(a, ped)
            end
        end
    end
end

-- ---------------------------------------------------------------------------------------------
-- Épargner
-- ---------------------------------------------------------------------------------------------
-- Le jeu ne propose pas de parler à un ennemi : tant qu'il se rend, il est du même groupe que vous.
local function pacifier(s: Suivi, ped: string)
    local ok, g = appel("PED::GET_PED_RELATIONSHIP_GROUP_HASH", "h->u32", ped)
    local ok2, avant = appel("PED::GET_PED_RELATIONSHIP_GROUP_HASH", "h->u32", s.h)
    if ok and ok2 and type(g) == "number" and g ~= 0 and type(avant) == "number" then
        s.groupe = s.groupe or avant
        appel("PED::SET_PED_RELATIONSHIP_GROUP_HASH", "h,u32->", s.h, g)
    end
end

local function rendre_groupe(s: Suivi)
    if s.groupe ~= nil then
        appel("PED::SET_PED_RELATIONSHIP_GROUP_HASH", "h,u32->", s.h, s.groupe)
        s.groupe = nil
    end
end

-- Il a perdu : ses hommes s'arrêtent là, le jeu les fait repartir à leur vie.
local function calmer_amis(s: Suivi, ped: string)
    local sc = scene
    if sc ~= nil and sc.chef == s then
        for _, a in sc.amis do
            if not a.fini and existe(a.h) then
                pacifier(a, ped)
                if a.sol == nil and a.mourant == nil then -- un homme assommé reste où il est
                    NpcDirector.clear_tasks(a.h)
                    NpcDirector.set_ambient_wander(a.h)
                end
                a.fini = true
            end
        end
    end
end

-- On n'épargne le rival qu'une fois tous ses hommes hors d'état de nuire : morts, assommés ou en fuite.
local LOIN = 80 -- m
local CALME = 15 -- s sans se battre : il a renoncé
local COUCHE = 4 -- s au sol sans se relever : le jeu ne dit pas toujours qu'il est assommé
local function couche(s: Suivi): boolean
    if (vrai("PED::_IS_PED_LYING_DOWN", "h->b", s.h) or vrai("PED::_IN_DOWNED_MOTION_STATE", "h->b", s.h)
        or vrai("PED::IS_PED_RAGDOLL", "h->b", s.h)) and not vrai("TASK::IS_PED_GETTING_UP", "h->b", s.h) then
        s.couche = s.couche or etat.t
        return etat.t - (s.couche :: number) >= COUCHE
    end
    s.couche = nil
    return false
end

local function hommes_restants(s: Suivi): number
    local sc = scene
    if sc == nil or sc.chef ~= s then
        return 0
    end
    local n = 0
    for _, a in sc.amis do
        a.hors = a.hors or a.fini or a.compte or a.sol ~= nil or a.mourant ~= nil or a.pret and a.dist > LOIN or not existe(a.h)
            or vrai("ENTITY::IS_ENTITY_DEAD", "h->b", a.h)
        if not a.hors and a.pret and (couche(a) or etat.t - a.combat > CALME) then
            a.hors = true
            log(string.format("un de ses hommes ne se bat plus : %s, à %d m", if a.couche then "au sol" else "calme", a.dist))
        end
        if not a.hors then
            n += 1
        end
    end
    return n
end

local function epargner(s: Suivi, ped: string)
    local p = s.p
    if p == nil then
        return
    end
    local r = Rules.epargner(etat, p)
    relation(p, if r == "paix" then "paix" else "epargne")
    s.epargne = etat.t
    dernier_coup = -1e6
    appel("ENTITY::CLEAR_ENTITY_LAST_DAMAGE_ENTITY", "h->", s.h)
    log(string.format("épargné : %s, rancune %d -> %s", Rules.affiche(p), p.rancune, r))
    notifier(if r == "paix" then string.format("You spared %s. It's over between you.", Rules.affiche(p))
        else string.format("You spared %s.", Rules.affiche(p)))
    changer_profil(ped, Rules.PROFIL.epargne, "épargné")
end

-- Les coups de l'enchaînement en cours quand il se rend ne comptent pas comme une humiliation. Ils peuvent le tuer.
local function sursis(s: Suivi, oui: boolean)
    if oui or s.abri ~= nil then
        s.abri = if oui then etat.t else nil
        if not oui and s.rendu ~= nil then -- à partir d'ici, vos coups comptent
            appel("ENTITY::CLEAR_ENTITY_LAST_DAMAGE_ENTITY", "h->", s.h)
            s.guet = true
        end
    end
end

-- Il repart ; la suite dépend de ce que vous avez choisi.
function laisser_partir(s: Suivi)
    nommer(s.h, s.p :: Personne, false)
    sursis(s, false)
    rendre_groupe(s)
    appel("TASK::_EASE_PED_OUT_OF_INTIMIDATED_TASK", "h,b->", s.h, false)
    appel("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", s.h, false)
    NpcDirector.clear_tasks(s.h)
    NpcDirector.set_ambient_wander(s.h)
end

local function humilier(s: Suivi, ped: string)
    local p = s.p :: Personne
    s.choix = "provoque"
    Rules.humilier(etat, p)
    relation(p, "humilie")
    log(string.format("provoqué : %s, rancune %d", Rules.affiche(p), p.rancune))
    notifier(string.format("You kept hitting %s after they gave up. They won't forget it.", Rules.affiche(p)))
    changer_profil(ped, Rules.PROFIL.humilier, "provoqué")
    laisser_partir(s)
end

-- Mis au sol par vous, il abandonne aussitôt et supplie (tâche « intimidé » du jeu). Vos actions du jeu décident : « Greet » (affiché
-- « Spare ») l'épargne ; le frapper encore, sans le tuer, en fait un ennemi plus acharné. Sans choix, il finit par partir.
local ATTENTE_CHOIX = 45
local REPIT = 4 -- s sans nouveau coup : vous avez fini de le frapper
local SANTE_RENDU = 100 -- au plus, une fois rendu : il perd sa résistance de rival. Jamais soigné, jamais protégé : s'il meurt, il meurt

local function sante_max(h: string): number
    local ok, n = appel("PED::GET_PED_MAX_HEALTH", "h->i32", h)
    return if ok and type(n) == "number" and n > 0 then n else 100
end

-- Rendu, puis abattu par vous : il est mort, on ne le réveille pas. Le jeu le met souvent K.O. au lieu de le dire mort.
local function abattre(s: Suivi, ped: string): boolean
    if s.rendu == nil or s.epargne ~= nil or s.choix ~= nil or s.fini then
        return false
    end
    if s.abattu == nil then
        if etat.t - dernier_tir > 1
            or not (s.baisse ~= nil and s.baisse > (s.rendu :: number) and etat.t - s.baisse < 1
                or vrai("ENTITY::HAS_ENTITY_BEEN_DAMAGED_BY_ENTITY", "h,h,b,b->b", s.h, ped, true, true))
            or not (s.sante <= SANTE_A_TERRE or a_terre(s.h) or vrai("PED::IS_PED_INCAPACITATED", "h->b", s.h)) then
            return false
        end
        s.abattu = etat.t
        log(string.format("abattu après sa reddition, santé %d : il meurt", s.sante))
    end
    appel("ENTITY::SET_ENTITY_HEALTH", "h,i32,u64,u64,b,b->", s.h, 0, "0x0000000000000000", "0x0000000000000000", false, false)
    if etat.t - (s.abattu :: number) > 2 then
        log("le jeu ne le dit pas mort : compté mort")
        dernier_coup = etat.t
        est_mort(s, ped)
    end
    return true
end

local function reveiller(s: Suivi)
    log("K.O. : on le réveille")
    appel("PED::SET_PED_CAN_BE_INCAPACITATED", "h,b->", s.h, false)
    appel("PED::_REMOVE_KNOCKED_OUT_STATE", "h->", s.h)
    -- Il restait évanoui à chaque essai : 50 points, 100 points, tâche ordinaire effacée, rien n'y faisait (Zanmi, Piman, 29/12).
    -- Dès le deuxième essai, on lui rend assez de santé et on coupe net l'évanouissement, qui est une tâche du jeu.
    if (s.tours or 0) >= 2 and vrai("PED::IS_PED_INCAPACITATED", "h->b", s.h) then
        local assez = math.max(SANTE_RENDU, math.floor(sante_max(s.h) * 0.6))
        if s.sante < assez then
            appel("ENTITY::SET_ENTITY_HEALTH", "h,i32,u64,u64,b,b->", s.h, assez, "0x0000000000000000", "0x0000000000000000", false, false)
            s.sante = assez
        end
        NpcDirector.clear_tasks(s.h, true)
        log(string.format("évanouissement coupé : santé %d, encore évanoui %s", s.sante,
            tostring(vrai("PED::IS_PED_INCAPACITATED", "h->b", s.h))))
    end
end

-- Tombé pour de bon, et pas seulement bousculé.
local function au_sol(s: Suivi): boolean
    if vrai("PED::_IS_PED_LYING_DOWN", "h->b", s.h) or vrai("PED::_IN_DOWNED_MOTION_STATE", "h->b", s.h) then
        return true
    elseif vrai("PED::IS_PED_RAGDOLL", "h->b", s.h) then
        s.chute = s.chute or etat.t
        return etat.t - (s.chute :: number) >= 0.4
    end
    s.chute = nil
    return false
end

-- Comment il supplie : la tâche du jeu, avec deux jeux d'options, puis deux tâches voisines si le jeu la refuse.
local FACONS = {
    { nom = "intimidé", options = { false, false, false, false, false } },
    { nom = "intimidé, variante", options = { true, false, true, true, false } },
    { nom = "recroquevillé" },
    { nom = "mains levées" },
}
local DEBOUT = 4
local function supplie(s: Suivi): boolean
    if s.facon <= 2 then
        return vrai("PED::_IS_PED_INTIMIDATED", "h->b", s.h)
    end
    return s.facon == 4 or vrai("PED::_IS_PED_COWERING", "h->b", s.h)
end

local function desarmer(s: Suivi)
    local ok, nue = appel("WEAPON::_GET_DEFAULT_UNARMED_WEAPON_HASH", "h->u32", s.h)
    appel("WEAPON::SET_CURRENT_PED_WEAPON", "h,u32,b,i32,b,b,i32->", s.h,
        if ok and type(nue) == "number" and nue ~= 0 then nue else 0xA2719263, true, 0, false, false, 4)
end

local function supplier(s: Suivi, ped: string)
    local f = FACONS[s.facon]
    local o = f.options
    log("il supplie : " .. f.nom)
    if o ~= nil then
        appel("TASK::_TASK_INTIMIDATED_2", "h,h,i32,b,b,b,b,b->b", s.h, ped, 0, o[1], o[2], o[3], o[4], o[5])
    elseif s.facon == 3 then
        appel("TASK::TASK_COWER", "h,i32,h,i32->", s.h, 60000, ped, 0)
    else
        appel("TASK::TASK_HANDS_UP", "h,i32,h,i32,i32->", s.h, 60000, ped, -1, 0)
    end
end
local INSISTER = 10 -- essais, un toutes les 2 s ; ensuite il reste au sol, et vous pouvez quand même choisir
local function supplie_au_sol(s: Suivi): boolean
    return vrai("PED::_IS_PED_INTIMIDATED", "h->b", s.h) or vrai("PED::_IS_PED_COWERING", "h->b", s.h)
end
local function gisant(s: Suivi): boolean
    return vrai("PED::IS_PED_INCAPACITATED", "h->b", s.h) or au_sol(s) and not supplie_au_sol(s)
end
local SALUER = 0xF63A17F9 -- INPUT_INTERACT_LOCKON_POS
local PORTEE_RENDU = 60 -- mètres
local function suivre_redditions(ped: string)
    for _, s in suivis do
        local p = s.p
        -- Votre enchaînement en cours est terminé : la suite est un choix.
        if s.abri ~= nil and s.rendu ~= nil and etat.t - s.rendu > 1
            and (etat.t - dernier_coup > 0.8 or etat.t - s.rendu > 3) then
            sursis(s, false)
        end
        if abattre(s, ped) then
            continue
        end
        if p == nil or not compte_pour_vous(s) or s.fini or s.epargne ~= nil or s.choix ~= nil or s.mourant ~= nil then
            continue
        end
        if s.rendu == nil then
            if s.dist > PORTEE_RENDU then
                continue -- trop loin pour que vous puissiez choisir
            end
            local tombe = s.pret and s.blesse and au_sol(s)
            if tombe or s.sol == nil and s.pret and s.blesse and s.sante <= sante_max(s.h) * Rules.seuil(p) then
                s.rendu = etat.t
                log(string.format("se rend : %s, santé %d, %s", Rules.affiche(p), s.sante,
                    if s.sol ~= nil then "mis K.O." elseif tombe then "au sol" else "à bout"))
                sursis(s, true)
                appel("PED::SET_PED_CAN_BE_TARGETED_WHEN_INJURED", "h,b->", s.h, true)
                if s.sol ~= nil then
                    s.reveil = etat.t
                    reveiller(s)
                end
                if s.sante > SANTE_RENDU then
                    appel("ENTITY::SET_ENTITY_HEALTH", "h,i32,u64,u64,b,b->", s.h, SANTE_RENDU, "0x0000000000000000", "0x0000000000000000", false, false)
                    s.sante = SANTE_RENDU -- cette baisse-là vient de nous
                end
                appel("ENTITY::CLEAR_ENTITY_LAST_DAMAGE_ENTITY", "h->", s.h)
                appel("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", s.h, true)
                local restants = hommes_restants(s)
                if restants == 0 then
                    pacifier(s, ped) -- sinon, ses propres hommes s'en prendraient à lui
                end
                -- Donné pendant qu'il est au sol : le jeu le fait passer du sol à assis, sans le relever.
                if not tombe then
                    NpcDirector.clear_tasks(s.h)
                end
                p.secret = nil -- il se rend : le choix à faire donne son nom
                desarmer(s)
                if not tombe and s.sol == nil and s.sante > SANTE_A_TERRE then
                    s.facon = DEBOUT -- encore sur ses jambes : il lève les mains, face à vous
                end
                supplier(s, ped)
                s.mains = etat.t
                if restants == 0 then
                    s.libre = etat.t
                    calmer_amis(s, ped)
                    nommer(s.h, p, true)
                    notifier(string.format("%s gives up. Spare them, or make them pay.", Rules.affiche(p)))
                else
                    log(string.format("ses hommes se battent encore : %d", restants))
                    notifier(string.format("%s gives up, but their crew is still fighting. Take them all out first.", Rules.affiche(p)))
                end
            end
            continue
        end
        if s.libre == nil then
            s.combat = etat.t -- pas « parti » pendant que vous vous occupez des autres
            if hommes_restants(s) == 0 then
                s.libre = etat.t
                log("plus personne pour le défendre : on peut l'épargner")
                pacifier(s, ped)
                calmer_amis(s, ped)
                -- Les balles perdues du combat ne comptent pas comme des coups après sa reddition.
                appel("ENTITY::CLEAR_ENTITY_LAST_DAMAGE_ENTITY", "h->", s.h)
                nommer(s.h, p, true)
                notifier(string.format("%s has no one left. Spare them, or make them pay.", Rules.affiche(p)))
            end
        end
        if s.libre ~= nil and s.guet and vrai("ENTITY::HAS_ENTITY_BEEN_DAMAGED_BY_ENTITY", "h,h,b,b->b", s.h, ped, true, true) then
            appel("ENTITY::CLEAR_ENTITY_LAST_DAMAGE_ENTITY", "h->", s.h)
            if s.tape == nil then
                log("frappé après sa reddition")
            end
            s.tape = etat.t
        end
        if s.tape ~= nil and etat.t - (s.tape :: number) > REPIT and not a_terre(s.h) then
            humilier(s, ped)
        elseif s.tape == nil and s.libre ~= nil and etat.t - (s.libre :: number) > ATTENTE_CHOIX then
            s.choix = "aucun"
            log("aucun choix : il repart")
            s.blesse = true -- il a bel et bien perdu contre vous
            a_survecu(s)
            laisser_partir(s)
        elseif gisant(s) then
            -- Évanoui, ou au sol sans supplier : on insiste sur la même supplication jusqu'à ce qu'il revienne à lui.
            local evanoui = vrai("PED::IS_PED_INCAPACITATED", "h->b", s.h)
            local debout = s.facon == DEBOUT -- il avait les mains levées et vous l'avez mis au sol
            if debout or etat.t - s.reveil > 2 and (s.mains == nil or etat.t - (s.mains :: number) > 2)
                and (evanoui or (s.tours or 0) < INSISTER) then
                s.tours = (s.tours or 0) + 1
                s.reveil = etat.t
                if evanoui or not debout then
                    reveiller(s) -- vos balles comptent toujours
                end
                if debout or not supplie(s) then
                    if s.tours % 3 == 0 then
                        NpcDirector.clear_tasks(s.h) -- une tâche précédente le retient peut-être
                    end
                    s.facon, s.tenu, s.mains = if s.tours % 4 == 0 then 2 else 1, false, etat.t
                    supplier(s, ped)
                end
            end
        elseif (s.tours or 0) > 0 and not supplie_au_sol(s) then
            log("revenu à lui : il supplie")
            s.tours, s.facon, s.tenu, s.mains = 0, 1, false, etat.t
            desarmer(s)
            supplier(s, ped)
        elseif s.mains == nil then
            if not vrai("PED::IS_PED_RAGDOLL", "h->b", s.h) or etat.t - s.rendu > 3 then
                s.mains = etat.t
                desarmer(s)
                supplier(s, ped)
            end
        elseif etat.t - s.mains > 2 and not supplie(s) and not vrai("PED::IS_PED_RAGDOLL", "h->b", s.h) then
            -- Refusée d'emblée : une autre façon. Interrompue plus tard : la même.
            if not s.tenu then
                s.facon = math.min(#FACONS, s.facon + 1)
            end
            s.mains = nil
        elseif not s.tenu and supplie(s) then
            s.tenu = true
            local etape = -1
            for i = 0, 15 do
                if vrai("TASK::_IS_INTIMIDATED_TASK_IN_STATE", "h,i32->b", s.h, i) then
                    etape = i
                end
            end
            log(string.format("il supplie bien (%s, étape %d)", FACONS[s.facon].nom, etape))
        end
    end
end

-- Mesure provisoire : ce que le jeu dit d'un passant que vous ciblez, pour comprendre pourquoi les actions du rival sont
-- grisées. Rien n'est changé.
local mesures, mesure_vu, mesure_t = 0, "", 0.0
local function mesurer_cible(dt: number)
    mesure_t += dt
    if mesures >= 25 or mesure_t < 0.5 then
        return
    end
    mesure_t = 0
    local b = buffer.create(16)
    if not vrai("PLAYER::GET_PLAYER_INTERACTION_TARGET_ENTITY", "i32,buf,b,b->b", 0, b, false, false) then
        mesure_vu = ""
        return
    end
    local h = buffer.readstring(b, 0, 16)
    if h == mesure_vu or not existe(h) then
        return
    end
    mesure_vu = h
    mesures += 1
    log(string.format("mesure : ciblé %s, abordable %s, intimidé %s", if suivis[h] then suivis[h].role or "autre" else "passant",
        tostring(vrai("PED::_GET_IS_PED_ALLOWED_TO_INTERACT", "h->b", h)), tostring(vrai("PED::_IS_PED_INTIMIDATED", "h->b", h))))
end

-- À chaque image : le jeu dit si un personnage vient d'être salué ou provoqué par vous.
local function suivre_choix(ped: string)
    for _, s in suivis do
        if s.libre ~= nil and s.choix == nil and s.epargne == nil and not s.fini and s.dist < 12 then
            local salut = vrai("PED::_GET_IS_PED_SAYING_HELLO_TO_PED", "h,h->b", s.h, ped)
            local salut2 = vrai("PED::_GET_IS_PED_SAYING_HELLO_TO_PED", "h,h->b", ped, s.h)
            local insulte = vrai("PED::_GET_IS_PED_INSULTING_PED", "h,h->b", s.h, ped)
            local insulte2 = vrai("PED::_GET_IS_PED_INSULTING_PED", "h,h->b", ped, s.h)
            local ok, parole = appel("AUDIO::_GET_PLAYING_SPEECH_CONTEXT", "h->u32", ped)
            local cible = buffer.create(16)
            local vu = vrai("PLAYER::GET_PLAYER_INTERACTION_TARGET_ENTITY", "i32,buf,b,b->b", 0, cible, false, false)
                and buffer.readstring(cible, 0, 16) == s.h
            if vu then
                s.vise = etat.t
            end
            -- Les actions « Greet » et « Antagonize » du jeu, quand c'est lui que le jeu cible.
            if etat.t - s.vise < 0.5 then
                if vrai("PAD::IS_CONTROL_JUST_PRESSED", "i32,u32->b", 0, SALUER) then
                    log("choix : Greet")
                    epargner(s, ped)
                    laisser_partir(s)
                    continue
                end
            end
            local signes = string.format("ciblé %s, abordable %s, bagarre %s, il se bat %s, salut %s/%s, provocation %s/%s, parole %s", tostring(vu), tostring(vrai("PED::_GET_IS_PED_ALLOWED_TO_INTERACT", "h->b", s.h)),
                tostring(vrai("PED::IS_PED_IN_MELEE_COMBAT", "h->b", ped)), tostring(vrai("PED::IS_PED_IN_COMBAT", "h,h->b", s.h, ped)),
                tostring(salut), tostring(salut2), tostring(insulte), tostring(insulte2),
                if ok and type(parole) == "number" then string.format("0x%08X", parole) else "?")
            if signes ~= s.signes then
                -- Ce qui était déjà vrai au moment de la reddition ne compte pas comme un choix.
                local premier = s.signes == ""
                s.signes = signes
                if not premier and (salut or salut2) then
                    epargner(s, ped)
                    laisser_partir(s)
                end
            end
        end
    end
end

-- L'invite du jeu sur lui, dès que vous approchez.
local INVITES = {
    { texte = "SPARE", modele = Prompt.DEFINITION, haut = 0.35 },
}
local poses: { number } = {}
local pose_sur: Suivi? = nil
local pose_echec = -1e6

local function retirer_invites()
    for _, id in poses do
        Prompt.remove(id)
    end
    poses, pose_sur = {}, nil
end

local function en_attente(s: Suivi): boolean
    return s.libre ~= nil and s.choix == nil and s.epargne == nil and not s.fini and s.mourant == nil and existe(s.h)
end

local function suivre_invites(ped: string)
    local s = pose_sur
    if s ~= nil then
        for i, id in poses do
            if Prompt.pressed(id) then
                retirer_invites()
                if en_attente(s) then
                    log("choix : " .. INVITES[i].texte)
                    epargner(s, ped)
                    laisser_partir(s)
                end
                return
            end
        end
    end
end

local function placer_invites()
    local mieux: Suivi? = nil
    for _, s in suivis do
        if en_attente(s) and s.dist < 3 and etat.t - (s.libre :: number) > 1
            and (mieux == nil or s.dist < (mieux :: Suivi).dist) then
            mieux = s
        end
    end
    local perdue = false
    for _, id in poses do
        perdue = perdue or not Prompt.exists(id)
    end
    if mieux == pose_sur and not perdue or mieux ~= nil and etat.t - pose_echec < 3 then
        return
    end
    retirer_invites()
    if mieux == nil then
        return
    end
    local habituel = Prompt.DEFINITION
    for i, v in INVITES do
        Prompt.DEFINITION = v.modele
        local ok, id, err = pcall(Prompt.on, (mieux :: Suivi).h, v.texte, 0, 0, v.haut)
        Prompt.DEFINITION = habituel
        if ok and id ~= nil then
            poses[i] = id
        else
            pose_echec = etat.t
            log("invite " .. v.texte .. " impossible : " .. tostring(if ok then err else id))
            break
        end
    end
    pose_sur = if next(poses) ~= nil then mieux else nil
end

-- ---------------------------------------------------------------------------------------------
-- Essai, depuis le menu de VISE
-- ---------------------------------------------------------------------------------------------
-- Dans le menu de VISE (« Extensions & Custom Menus »), et nulle part ailleurs : aucune touche.
local venue_demandee, par_texto = false, false
local function essai()
    if not venue_demandee then
        return
    end
    venue_demandee = false
    if par_texto and avis ~= nil then
        log(string.format("essai : %s arrive déjà, dans %d s", Rules.affiche((avis :: any).p), (avis :: any).reste))
        return
    end
    if scene ~= nil then
        log("essai : une rencontre est déjà en cours")
        return
    end
    -- Moins de trois ennemis : en crée un, d'un autre gang ; sinon, ils reviennent à tour de rôle. Ceux en paix ne comptent pas.
    local rivaux = Rules.ennemis(etat)
    local p: Personne? = nil
    if #rivaux < Rules.ESSAI_RIVAUX then
        p = Rules.inconnu(etat, Rules.modele_essai(etat))
        if p ~= nil then
            etat.naissance = -1e6
            local x, y = position(moi :: string)
            if x ~= nil then
                Rules.situer(p, x, y)
            end
            Rules.survit(etat, p, true, true)
            log("essai : rival d'essai créé : " .. Rules.affiche(p) .. ", " .. Rules.nom_gang(p.gang))
        end
    else
        for _, q in rivaux do
            if p == nil or q.vu < (p :: Personne).vu then
                p = q
            end
        end
    end
    if p == nil then
        log("essai : aucun rival disponible")
        return
    end
    if par_texto then
        prevenir(p, 1, true)
    else
        commencer(p, 1, true)
    end
end

-- ---------------------------------------------------------------------------------------------
-- Boucle
-- ---------------------------------------------------------------------------------------------
if ESSAI and vise.exports ~= nil then
    vise.exports.provide("rivals.essai", function(): boolean -- appelé par 00_tests.luau
        venue_demandee, par_texto = true, false
        return true
    end)
    vise.exports.provide("rivals.essai_texto", function(): boolean -- son texto, puis lui, 3 minutes après
        venue_demandee, par_texto = true, true
        return true
    end)
end
log("prêt")

-- Mode focus (les deux sticks) : le jeu peint tous les ennemis en rouge ; le rival a sa propre couleur, par la surbrillance
-- du jeu. Éteinte en dehors du focus.
local OR = { 1.0, 0.72, 0.0 }
local eclaire: { [string]: boolean } = {}
local focus = false
local function eclairer(h: string, oui: boolean): boolean
    return (appel("GRAPHICS::_SET_HIGHLIGHT_FOR_ENTITY", "h,b,v3->", h, oui, OR[1], OR[2], OR[3]))
end

local function suivre_focus(la: { [number]: Carte.Present })
    local actif = false
    if next(la) ~= nil and moi ~= nil then
        for i = 0, 1 do -- deux cases, pas plus
            actif = actif or vrai("PLAYER::IS_SPECIAL_ABILITY_ACTIVE", "h,i32->b", moi, i)
        end
    end
    if actif ~= focus then
        focus = actif
        log("focus : " .. (if actif then "oui" else "non"))
    end
    for h in table.clone(eclaire) do
        if not actif or not existe(h) then
            if existe(h) then
                eclairer(h, false)
            end
            eclaire[h] = nil
        end
    end
    if actif then
        for _, v in la do
            if not eclaire[v.h] then
                eclaire[v.h] = eclairer(v.h, true)
                log("couleur du rival : " .. (if eclaire[v.h] then "demandée" else "refusée"))
            end
        end
    end
end

-- Le jeu peint les ennemis en rouge après l'entrée dans le focus, et de nouveau quand il en découvre : on redemande la
-- couleur du rival à chaque image, tant que le focus dure (sans effet si elle est déjà là).
local function tenir_couleur()
    for h in eclaire do
        if existe(h) then
            eclairer(h, true)
        end
    end
end

-- Les rivaux présents en personne, vivants, et une clé qui change avec leur liste.
local function presents(): ({ [number]: Carte.Present }, string)
    local r: { [number]: Carte.Present } = {}
    local cles = {}
    for h, s in suivis do
        local p = s.p
        if p ~= nil and p.rang > 0 and not p.paix and not p.secret and not s.fini and r[p.uid] == nil and table.find(etat.gens, p) ~= nil
            and existe(h) then
            local x, y, z = position(h)
            if x ~= nil then
                r[p.uid] = { h = h, x = x, y = y, z = z, texte = Rules.fiche(p), gang = p.gang }
                table.insert(cles, tostring(p.uid))
            end
        end
    end
    table.sort(cles)
    return r, table.concat(cles, ",")
end

local chrono = 0.0
local chrono_lent = 0.0
local chrono_carte = 2.0 -- la carte dès la première image : après un rechargement, elle resterait vide si on ouvre la pause
local chrono_blip = 0.0
local presents_vus = ""
local chrono_visite = 0.0

local publiees = ""
local function publier_bulles()
    if Rules.SURVOL then
        local l = Rules.bulles(etat)
        if l ~= publiees and pcall(vise.storage.set, "bulles", l) then
            publiees = l
        end
    end
end

vise.on_tick(function(dt: number)
    if dt <= 0 or vrai("MISC::_GET_PAUSE_STATE_FLAGS", "->b") then
        return
    end
    dt = math.min(dt, 0.5)
    local ped = joueur()
    if ped == nil then
        moi = nil
        abandonner("plus de joueur")
        return
    end
    if ped ~= moi then
        if moi ~= nil then
            abandonner("changement de personnage")
        end
        moi, mort = ped, false
    end
    reprendre_sans_module(dt)
    if a_reprendre ~= nil then
        abandonner("partie chargée")
        avis, depit = nil, nil
        etat = Rules.relire(a_reprendre)
        corriger()
        Trophees.oublier()
        a_reprendre = nil
        file = {}
        dernier_combat, dernier_coup, dernier_tir = -1e6, -1e6, -1e6
        local r = Rules.rivaux(etat)
        log(string.format("rivaux de cette partie : %d", #r))
        for _, p in r do
            log(string.format("  %s (%s), rang %d, %s", Rules.affiche(p), p.gang, p.rang,
                if p.tenue then "apparence connue" else "apparence inconnue"))
        end
    end
    etat.t += dt

    chrono_carte += dt
    chrono_blip += dt
    if focus then
        tenir_couleur()
    end
    if chrono_blip >= 0.05 then
        chrono_blip = 0
        local la, qui = presents()
        if qui ~= presents_vus then
            presents_vus = qui
            chrono_carte = 2 -- il vient d'apparaître ou de disparaître : la carte change tout de suite
        end
        Carte.bouger(la)
        suivre_focus(la)
    end
    if chrono_carte >= 2 then
        chrono_carte = 0
        publier_bulles()
        Carte.suivre(etat, (presents()))
        garder_courant()
    end

    tenir_allure()
    troupe:tick(dt)
    essai()
    suivre_choix(ped)
    suivre_invites(ped)
    -- Vos coups, à chaque image, seulement s'il y a quelqu'un à achever.
    if next(suivis) ~= nil and (vrai("PED::IS_PED_SHOOTING", "h->b", ped)
        or vrai("PED::IS_PED_IN_MELEE_COMBAT", "h->b", ped)) then
        dernier_coup = etat.t
        if vrai("PED::IS_PED_SHOOTING", "h->b", ped) then
            dernier_tir = etat.t
        end
    end

    chrono += dt
    if chrono < 0.25 then
        return
    end
    local ecoule = chrono
    chrono = 0

    local tombe = vrai("ENTITY::IS_ENTITY_DEAD", "h->b", ped) or vrai("PED::IS_PED_INCAPACITATED", "h->b", ped)
    suivre_messages(ecoule, not tombe)
    if tombe then
        retirer_invites()
        if not mort then
            mort = true
            defaite(ped)
        end
        return
    end
    mort = false

    if en_mission() then
        retirer_invites()
        if scene ~= nil or next(suivis) ~= nil then
            abandonner("mission")
        end
        return
    end

    local x, y, z = position(ped)
    if x == nil then
        return
    end
    suivre_club(ped, x, y, z)
    if club_depuis == nil then
        chercher_combattants(ped)
    end
    for _, s in table.clone(suivis) do
        if not s.fini then
            mesurer(s, ped, x, y, z)
        end
        if s.fini and (s.dist > 120 or not existe(s.h)) then
            perdre_de_vue(s)
        end
    end
    mesurer_cible(ecoule)
    Trophees.suivre(ped, x, y, z, ecoule)
    suivre_redditions(ped)
    placer_invites()
    suivre_prudent(ped)
    suivre_scene(ecoule, ped, x, y, z)
    suivre_avis(ecoule)
    suivre_depit(ecoule)

    chrono_visite += ecoule
    if chrono_visite >= 1 then
        chrono_visite = 0
        suivre_poches()
        if scene == nil and etat.t >= prochaine_visite and etat.t - dernier_combat > 20
            and not vrai("CAMERA::IS_SCREEN_FADED_OUT", "->b") then
            local p, d = Rules.chez_lui(etat, x, y, 170)
            if p ~= nil and d ~= nil then
                visiter(p, d)
            end
        end
    end

    chrono_lent += ecoule
    if chrono_lent >= 5 then
        chrono_lent = 0
        if scene == nil then
            local promu = Rules.promouvoir(etat)
            if promu ~= nil then
                notifier(string.format("%s now runs %s.", Rules.affiche(promu), promu.repaire :: string), promu)
            end
            local p = Rules.prochain(etat, x, y)
            if p ~= nil and avis == nil and occupe(ped) == nil then
                prevenir(p, math.random(5, 30), false)
            end
        end
    end
end)

-- Pour Coffres : le nom de cette arme si elle vient d'un rival tué, sinon nil.
if type((vise :: any).exports) == "table" then
    vise.exports.provide("rivals.club_gagne", function(nom: any): boolean -- fight_club_textes.luau ; nom : l'adversaire annoncé, s'il l'a été
        club_gagne, club_nom = true, if type(nom) == "string" then nom else nil
        return true
    end)
    vise.exports.provide("rivals.club_combat", function(oui: any): boolean -- un combat commence, ou finit sans victoire
        if oui == true then
            club_depuis = etat.t
        elseif club_depuis ~= nil then
            club_perdu = true
        end
        return true
    end)
    vise.exports.provide("rivals.essai_club", function(): boolean -- la prochaine victoire contre un membre de gang compte à coup sûr
        club_sur = true
        return true
    end)
    vise.exports.provide("rivals.arme", function(id: string): string?
        return if type(id) == "string" and #id == 16 then Trophees.nom(id) else nil
    end)
    -- Loose Ends : le corps d'un rival mort sans témoin a été trouvé ; quelqu'un des siens voudra le venger.
    vise.exports.provide("rivals.corps_trouve", function(modele: string, nom: string): boolean
        local ami = if type(modele) == "string" and etat ~= nil then Rules.inconnu(etat, modele) else nil
        if ami == nil then
            return false
        end
        local vengeur = Rules.meurt(etat, { rang = 1 } :: any, ami, false)
        relation(ami, "rival_tue") -- le gang ne le savait pas jusque-là
        log("corps trouvé : " .. nom .. ", vengeur " .. (if vengeur then Rules.affiche(vengeur) else "aucun"))
        if vengeur ~= nil then
            notifier(nom .. "'s crew found out." .. (if vengeur.secret then "" else " Someone will want revenge."))
        end
        return vengeur ~= nil
    end)
end

if type(vise.on_unload) == "function" then
    vise.on_unload(function()
        garder_courant()
        if charge then
            pcall(vise.storage.set, "relais", { t = vise.time.now(), chargements = chargements, etat = if a_reprendre ~= nil then a_reprendre else etat })
        end
        suivre_focus({})
        retirer_invites()
        Carte.vider()
        for _, s in suivis do
            if s.p ~= nil and s.rendu ~= nil and s.choix == nil and s.epargne == nil and existe(s.h) then
                laisser_partir(s) -- sinon il resterait à supplier sans personne pour lui répondre
            end
        end
        troupe:cleanup("release")
    end)
end
