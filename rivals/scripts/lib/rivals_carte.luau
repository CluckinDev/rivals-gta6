--!strict
-- Carte : une icône du jeu par rival, à son repaire ; au survol, sa fiche. Rangé dans « Story » (filtres de la carte).
-- Dès qu'un rival est présent en personne, son icône quitte le repaire et le suit.
-- Rien pour un simple survivant ni pour un rival en paix. Aucun enregistrement : tout vient de l'état des rivaux.

local GameUI = require("game_ui")
local Rules = require("rivals_rules")

local CATEGORIE = "rivals"
local POINT = 0x85C4987B -- BLIP_STYLE_WAYPOINT : visible à tous les zooms
-- Icône du jeu choisie le 29/12 : la silhouette à tête de mort, blanche à contour noir ; la même pour tous les gangs.
local ICONE = vise.joaat("blip_ambient_activity_shooting_range_undead")
local STYLE = { parent = POINT, sprite = ICONE, sprite_color = 0xFFFFFF, size = 1.25 }
-- Couleur demandée dans le type : la teinte nommée posée après coup (COLOR_WHITE) ne prend pas, l'icône sort turquoise (vu le 28/12).
local SECOURS = { -- si le jeu refuse cette icône : la maison du jeu, à ses couleurs
    parent = 0xFA79D23F, -- BLIP_STYLE_SAFEHOUSE : visible à tous les zooms
    sprite = 0x9386A142, -- BLIP_HOUSE
}

local Carte = {}
type Posee = { id: number, texte: string, x: number?, y: number? }
local styles: { [string]: number } = {} -- par gang
local posees: { [string]: Posee } = {} -- « @uid » à son repaire, « #uid » sur lui
local refus = 0
local refus_filtre = 0
local plainte = ""
local PERSONNE = "#" -- clé d'une icône posée sur quelqu'un : « #uid »

local function log(m: string)
    if m ~= plainte then -- le jeu refuse tant qu'il charge : une seule ligne
        plainte = m
        vise.log("rivals: carte : " .. m)
    end
end

-- Rangés dans « Story », avec les icônes d'histoire du jeu. Refusé trop longtemps : sans rangement.
local STORY = 0xD747071F
local function groupe(): number | boolean
    return if refus_filtre < 10 then STORY else false
end

local function preparer(gang: string): number?
    if styles[gang] ~= nil then
        return styles[gang]
    end
    local nom = CATEGORIE .. "_" .. gang
    local g = groupe()
    local function essayer(modele: any): (number?, string?)
        local s = table.clone(modele)
        s.category = if type(g) == "number" then g else nil
        return GameUI.map.style(nom, s)
    end
    local style, err = essayer(STYLE)
    if style == nil and g then
        refus_filtre += 1
        refus += 1 -- une seule attente pour les deux refus possibles
        log("rangement dans Story pas encore accepté : " .. tostring(err))
        return nil
    end
    if style == nil then
        refus += 1
        if refus < 10 then -- 20 s : le jeu finit peut-être de charger
            log("icône pas encore acceptée : " .. tostring(err))
            return nil
        end
        style, err = essayer(SECOURS)
    end
    if style == nil then
        log("style pas encore accepté : " .. tostring(err))
        return nil
    end
    local ok, cerr = GameUI.map.category(nom, { style = style, text = "Rival" })
    if not ok then
        log("catégorie pas encore acceptée : " .. tostring(cerr))
        return nil
    end
    styles[gang] = style
    log(string.format("style prêt : %s, Story %s", gang, if g then "oui" else "non"))
    return style
end

local function retirer(nom: string)
    if string.sub(nom, 1, #PERSONNE) == PERSONNE then
        GameUI.remove_blip(posees[nom].id)
    else
        GameUI.map.remove_poi(posees[nom].id)
    end
    posees[nom] = nil
end

-- À appeler de temps en temps : ne touche à la carte que si quelque chose a changé.
-- `presents` : par uid, où se trouvent les rivaux présents en personne.
export type Present = { h: string, x: number, y: number, z: number, texte: string, gang: string }
function Carte.suivre(e: Rules.Etat, presents: { [number]: Present })
    local voulues: { [string]: any } = {}
    for uid, v in Rules.repaires_occupes(e, presents) do
        voulues["@" .. uid] = v
    end
    for uid, v in presents do
        voulues[PERSONNE .. uid] = v
    end
    for nom, a in table.clone(posees) do
        local v = voulues[nom]
        if v == nil or v.texte ~= a.texte or a.x ~= nil and (v.x ~= a.x or v.y ~= a.y) then
            retirer(nom)
        end
    end
    for nom, v in voulues do
        if posees[nom] == nil then
            local style = preparer(v.gang)
            if style == nil then
                return
            end
            local id, err
            local coords = { x = v.x, y = v.y, z = v.z }
            local mobile = string.sub(nom, 1, #PERSONNE) == PERSONNE
            if mobile then -- l'icône du jeu elle-même : elle seule se déplace
                id, err = GameUI.blip({ coords = coords, style = style, text = v.texte })
            else
                id, err = GameUI.map.poi(nom, coords, CATEGORIE .. "_" .. v.gang, { text = v.texte, persist = false })
            end
            if id == nil then
                log("icône pas encore acceptée : " .. tostring(err))
                return
            end
            posees[nom] = { id = id, texte = v.texte, x = if mobile then nil else v.x, y = if mobile then nil else v.y }
            log(v.texte .. (if mobile then ", suivi en personne" else ", à " .. v.lieu))
        end
    end
end

-- Les icônes attachées à un personnage ne s'affichent pas dans cette version du jeu : on déplace la nôtre.
function Carte.bouger(presents: { [number]: Present })
    for uid, v in presents do
        local a = posees[PERSONNE .. uid]
        if a ~= nil then
            local ok, bouge = pcall(vise.native.call, "MAP::SET_BLIP_COORDS", "i32,v3->b", a.id, v.x, v.y, v.z)
            if not ok or bouge ~= true then
                retirer(PERSONNE .. uid) -- perdue : reposée au prochain passage
            end
        end
    end
end

function Carte.vider()
    for nom in table.clone(posees) do
        retirer(nom)
    end
end

return Carte
