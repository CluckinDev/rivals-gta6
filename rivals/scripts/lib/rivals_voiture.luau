--!strict
-- Une voiture pour l'arrivée d'un rival : créée sur une route, retrouvée (VISE ne rend pas de poignée), conduite
-- jusqu'à vous par la tâche du jeu, puis rendue au jeu.
-- Recherche de la voiture d'après Perpetuity (driveby.luau, licence MIT) : liste des véhicules avant et après.

local Voiture = {}

local AUCUN = string.rep("\0", 16)
local CONDUITE = 0x104083

local function appel(nom: string, sig: string, ...: any): (boolean, ...any)
    return pcall(vise.native.call, nom, sig, ...)
end

local function existe(h: any): boolean
    if type(h) ~= "string" or #h ~= 16 or h == AUCUN then
        return false
    end
    local ok, v = appel("ENTITY::DOES_ENTITY_EXIST", "h->b", h)
    return ok and v == true
end

local function vehicules(x: number, y: number, z: number, rayon: number): { string }?
    local ok, lot = appel("ITEMSETS::CREATE_ITEMSET", "b->i32", true)
    if not ok or type(lot) ~= "number" or lot < 0 then
        return nil
    end
    local l: { string } = {}
    local ok2, n = appel("ENTITY::_GET_ENTITIES_NEAR_POINT", "v3,f32,i32,i32->i32", x, y, z, rayon, lot, 2)
    if ok2 and type(n) == "number" and n > 0 then
        for i = 0, math.min(n, 40) - 1 do
            local ok3, objet = appel("ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET", "i32,i32->i32", i, lot)
            if ok3 and type(objet) == "number" then
                local ok4, h = appel("MISC::_GET_VEHICLE_FROM_INDEXED_ITEM", "i32->h", objet)
                if ok4 and existe(h) then
                    table.insert(l, h)
                end
            end
        end
    end
    appel("ITEMSETS::DESTROY_ITEMSET", "i32->", lot)
    return if ok2 then l else nil
end

-- Un point de route entre `dmin` et `dmax` mètres, avec son cap en radians.
function Voiture.route(x: number, y: number, z: number, dmin: number, dmax: number): (number?, number, number, number)
    local a = math.random() * 2 * math.pi
    local d = dmin + math.random() * (dmax - dmin)
    local pos, cap = buffer.create(16), buffer.create(16)
    local ok, trouve = appel("PATH::GET_CLOSEST_VEHICLE_NODE_WITH_HEADING", "v3,buf,buf,i32->b", x + d * math.cos(a),
        y + d * math.sin(a), z, pos, cap, 1)
    if not ok or trouve ~= true then
        return nil, 0, 0, 0
    end
    local rx, ry, rz = buffer.readf32(pos, 0), buffer.readf32(pos, 4), buffer.readf32(pos, 8)
    local e = math.sqrt((rx - x) ^ 2 + (ry - y) ^ 2)
    if not (e >= dmin * 0.8 and e <= dmax * 1.3) or math.abs(rz - z) > 25 then
        return nil, 0, 0, 0
    end
    local c = buffer.readf32(cap, 0)
    if c ~= c then
        c = 0
    elseif math.abs(c) > 6.3 then
        c = math.rad(c)
    end
    return rx, ry, rz, c
end

-- La route la plus proche du point ; le point lui-même s'il n'y en a pas à moins de 60 m.
function Voiture.pres(x: number, y: number, z: number): (number, number, number)
    local pos, cap = buffer.create(16), buffer.create(16)
    local ok, trouve = appel("PATH::GET_CLOSEST_VEHICLE_NODE_WITH_HEADING", "v3,buf,buf,i32->b", x, y, z, pos, cap, 1)
    if ok and trouve == true then
        local rx, ry, rz = buffer.readf32(pos, 0), buffer.readf32(pos, 4), buffer.readf32(pos, 8)
        if (rx - x) ^ 2 + (ry - y) ^ 2 < 3600 then
            return rx, ry, rz
        end
    end
    return x, y, z
end

-- Vous roulez bien sur une route (ni en bateau, ni en l'air) ?
function Voiture.sur_route(x: number, y: number, z: number): boolean
    local pos, cap = buffer.create(16), buffer.create(16)
    local ok, trouve = appel("PATH::GET_CLOSEST_VEHICLE_NODE_WITH_HEADING", "v3,buf,buf,i32->b", x, y, z, pos, cap, 1)
    return ok and trouve == true and math.abs(buffer.readf32(pos, 8) - z) < 8
        and (buffer.readf32(pos, 0) - x) ^ 2 + (buffer.readf32(pos, 4) - y) ^ 2 < 25 ^ 2
end

-- Aucun autre véhicule à cet endroit ?
function Voiture.libre(v: string, x: number, y: number, z: number): boolean
    local l = vehicules(x, y, z, 8)
    for _, h in l or {} do
        if h ~= v then
            return false
        end
    end
    return l ~= nil
end

function Voiture.poser(v: string, x: number, y: number, z: number, cap: number)
    appel("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", v, x, y, z + 0.5, false, false, false, 0.0)
    appel("ENTITY::SET_ENTITY_HEADING", "h,f32->", v, math.deg(cap))
    appel("VEHICLE::SET_VEHICLE_ON_GROUND_PROPERLY", "h,b,i32,b->b", v, false, 0, false)
end

-- Création. `avancer(dt)` rend nil tant que ce n'est pas fini, puis la voiture, ou false.
function Voiture.creer(nom: string, places: number, x: number, y: number, z: number, cap: number, log: (string) -> ())
    local J = { t = 0.0, occupee = false }
    local m = vise.mm3_64(nom)
    local avant: { [string]: boolean } = {}
    local phase = "modele"
    appel("STREAMING::REQUEST_MODEL", "u64->", m)

    local function finir()
        if m ~= nil then
            appel("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", m)
            m = nil :: any
        end
    end
    J.annuler = finir

    local function rate(raison: string): boolean
        finir()
        log("voiture (" .. nom .. ") : " .. raison)
        return false
    end

    function J.avancer(dt: number): any
        J.t += dt
        if phase == "modele" then
            local ok, pret = appel("STREAMING::HAS_MODEL_LOADED", "u64->b", m)
            if not ok or pret ~= true then
                return if J.t > 8 then rate("modèle pas chargé") else nil
            end
            local ok2, n = appel("VEHICLE::GET_VEHICLE_MODEL_NUMBER_OF_SEATS", "u64->i32", m)
            if ok2 and type(n) == "number" and n < places then
                return rate(string.format("%d places seulement", n))
            end
            local l = vehicules(x, y, z, 18)
            if l == nil then
                return rate("liste des véhicules illisible")
            end
            for _, h in l do
                avant[h] = true
                local ok3, vx, vy = appel("ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, true)
                if ok3 and type(vx) == "number" and (vx - x) ^ 2 + (vy - y) ^ 2 < 20 then
                    J.occupee = true
                    return rate("place occupée")
                end
            end
            local ok4, pris = appel("VISE::_CREATE_VEHICLE", "u64,v3,f32->i32", m, x, y, z + 0.5, cap)
            if ok4 and pris == 0 and J.t < 10 then
                return nil -- file du jeu occupée
            elseif not ok4 or pris ~= 1 then
                return rate("création refusée : " .. tostring(pris))
            end
            phase, J.t = "cherche", 0
            return nil
        end
        local l = vehicules(x, y, z, 18) or {}
        for _, h in l do
            if not avant[h] then
                local ok, mv = appel("ENTITY::GET_ENTITY_MODEL", "h->u64", h)
                if ok and type(mv) == "string" and string.upper(mv) == string.upper(tostring(m)) then
                    appel("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", h, true, true)
                    finir()
                    log(string.format("voiture (%s) trouvée en %.1f s", nom, J.t))
                    return h
                end
            end
        end
        return if J.t > 5 then rate(string.format("créée mais introuvable (%d véhicule(s) autour)", #l)) else nil
    end
    return J
end

function Voiture.monter(v: string, h: string, siege: number)
    appel("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", h, true)
    appel("PED::SET_PED_INTO_VEHICLE", "h,h,i32->", h, v, siege)
end

function Voiture.a_bord(h: string): boolean
    local ok, v = appel("PED::IS_PED_IN_ANY_VEHICLE", "h,b,b,b->b", h, false, false, false)
    return ok and v == true
end

function Voiture.demarrer(v: string)
    appel("VEHICLE::SET_VEHICLE_ENGINE_ON", "h,b,b,b->", v, true, true, false)
end

function Voiture.conduire(v: string, x: number, y: number, z: number, vitesse: number)
    appel("TASK::_TASK_VEHICLE_DRIVE_TO_COORD_2", "h,v3,f32,i32,i32,f32,f32->", v, x, y, z, vitesse, 0, CONDUITE,
        10.0, 8.0)
end

-- Poursuite : la tâche du jeu, celle de ses propres poursuites.
function Voiture.poursuivre(pilote: string, cible: string)
    appel("PED::SET_DRIVER_ABILITY", "h,f32->", pilote, 1.0)
    appel("PED::SET_DRIVER_AGGRESSIVENESS", "h,f32->", pilote, 0.7)
    appel("TASK::TASK_VEHICLE_CHASE", "h,h,i32->", pilote, cible, 0)
end

-- En route, ils restent à bord et peuvent tirer par la fenêtre ; ensuite, ils redeviennent libres de descendre.
-- (Réglages de combat du jeu en 1.0.2.1 : 61 tirer d'un véhicule, 75 quitter le véhicule.)
function Voiture.rester(h: string, oui: boolean)
    appel("PED::SET_PED_COMBAT_ATTRIBUTES", "h,i32,b->", h, 61, true)
    appel("PED::SET_PED_COMBAT_ATTRIBUTES", "h,i32,b->", h, 75, not oui)
end

function Voiture.elan(v: string, vitesse: number)
    appel("VEHICLE::SET_VEHICLE_FORWARD_SPEED", "h,f32,b->", v, vitesse, false)
end

-- Fin de la poursuite : il reprend sa route.
function Voiture.partir(v: string, pilote: string)
    appel("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", pilote, false)
    appel("TASK::TASK_VEHICLE_DRIVE_WANDER", "h,h,f32,u32,b->", pilote, v, 16.0, 786603, false)
end

function Voiture.descendre(v: string, h: string)
    appel("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", h, false)
    appel("TASK::TASK_LEAVE_VEHICLE", "h,h,i32,h,u64,i32->", h, v, 0, AUCUN, "0x0000000000000000", 0)
end

function Voiture.vitesse(v: string): number
    local ok, n = appel("ENTITY::GET_ENTITY_SPEED", "h->f32", v)
    return if ok and type(n) == "number" then n else 0
end

function Voiture.rendre(v: string)
    if existe(v) then
        appel("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED", "buf->", buffer.fromstring(v))
    end
end

return Voiture
