--!strict
-- L'apparence d'un personnage : la liste des pièces (« kits ») que le jeu lui a mises, corps compris (tête, cheveux,
-- peau), relevée sur lui puis remise à un personnage du même modèle.
-- Lecture d'après The Contractor ; pose d'après Leonida Patrol et ofhorse (mêmes fonctions du jeu, même ordre).
-- Forme enregistrée : « KIT,KIT:VARIANTE,… » en hexadécimal ; sans variante, c'est la courante, 44E21C90.

local Tenue = {}

local BASE = 0x44E21C90
local AUCUN = string.rep("\0", 16)
local MAX_KITS = 90

type Piece = { kit: number, var: number }

local function appel(nom: string, sig: string, ...: any): (boolean, ...any)
    return pcall(vise.native.call, nom, sig, ...)
end

local function pieces(ped: string): { Piece }?
    local ok, brut = appel("PED::_GET_EQUIPPED_ITEM_KIT_DATA_FOR_PED", "h->u64", ped)
    local a = if ok then tonumber(brut) else nil
    if a == nil or a < 0x10000 or a >= 0x7FFFFFFFF000 then
        return nil
    end
    local tete = vise.memory.read(a, 0x28)
    if tete == nil or buffer.len(tete) < 0x28 then
        return nil
    end
    local n, taille = buffer.readu32(tete, 8), buffer.readu32(tete, 0x10)
    if n == 0 or n > MAX_KITS or taille < 12 or taille > 64 then
        return nil
    end
    local b = vise.memory.read(a + 0x28, n * taille)
    if b == nil or buffer.len(b) < n * taille then
        return nil
    end
    local l: { Piece } = {}
    for i = 0, n - 1 do
        local kit = buffer.readu32(b, i * taille)
        if kit ~= 0 then
            table.insert(l, { kit = kit, var = buffer.readu32(b, i * taille + 4) })
        end
    end
    return if #l >= 3 then l else nil
end

function Tenue.lire(ped: string): string?
    local l = pieces(ped)
    if l == nil then
        return nil
    end
    local t: { string } = {}
    for _, p in l do
        table.insert(t, if p.var == BASE then string.format("%08X", p.kit)
            else string.format("%08X:%08X", p.kit, p.var))
    end
    return table.concat(t, ",")
end

function Tenue.valide(s: any): boolean
    return type(s) == "string" and #s >= 26 and #s <= MAX_KITS * 18 and string.match(s, "^[%x:,]+$") ~= nil
end

local function decoder(s: string): { Piece }
    local l: { Piece } = {}
    for _, m in string.split(s, ",") do
        local k, v = string.match(m, "^(%x%x%x%x%x%x%x%x):?(%x*)$")
        if k ~= nil then
            table.insert(l, { kit = tonumber(k, 16) :: number,
                var = if v ~= nil and #v == 8 then tonumber(v, 16) :: number else BASE })
        end
    end
    return l
end

-- Combien de pièces de `voulu` sont portées, sur combien.
function Tenue.comparer(voulu: string, porte: string?): (number, number)
    local a: { [number]: boolean } = {}
    if porte ~= nil then
        for _, p in decoder(porte) do
            a[p.kit] = true
        end
    end
    local n, bons = 0, 0
    for _, p in decoder(voulu) do
        n += 1
        bons += if a[p.kit] then 1 else 0
    end
    return bons, n
end

-- Une pose en cours. `avancer(dt)` rend nil tant que ce n'est pas fini, puis "ok", "inchange" (il garde son
-- apparence) ou "rate" (apparence peut-être incomplète : à remplacer).
function Tenue.poser(ped: string, voulu: string, log: (string) -> ())
    local J = { t = 0.0 }
    local coll: number? = nil
    local phase = "pieces"
    local reste = decoder(voulu)
    local requete: string? = nil
    local pause = 0.0

    local function rendre()
        if coll ~= nil then
            appel("MISC::_RELEASE_OUTFIT_COLLECTION", "i32->", coll)
            coll = nil
        end
    end
    J.annuler = rendre

    local function fin(r: string, m: string): string
        rendre()
        log("apparence : " .. m)
        return r
    end

    function J.avancer(dt: number): string?
        J.t += dt
        pause -= dt
        if pause > 0 then
            return nil
        end
        pause = 0.1
        if phase == "pieces" then
            local bons, n = Tenue.comparer(voulu, Tenue.lire(ped))
            if n > 0 and bons == n then
                return fin("ok", "déjà la bonne")
            end
            if coll == nil then
                local ok, c = appel("MISC::_REQUEST_OUTFIT_COLLECTION", "->i32")
                if not ok or type(c) ~= "number" then
                    return fin("inchange", "le jeu ne donne pas de collection : " .. tostring(c))
                end
                coll = c
            end
            -- Une pièce que le jeu n'a pas encore chargée est refusée : elle est redemandée.
            local encore: { Piece } = {}
            for _, p in reste do
                local ok, mis = appel("MISC::_INSERT_OUTFIT_COLLECTION_ITEM", "i32,u64->b", coll,
                    string.format("0x%08X%08X", p.var, p.kit))
                if not ok or mis ~= true then
                    table.insert(encore, p)
                end
            end
            reste = encore
            if #reste > 0 then
                if J.t < 4 then
                    return nil
                end
                local corps = 0
                for _, p in reste do
                    local ok, du_corps = appel("MISC::_IS_KIT_MANAGED", "u32->b", p.kit)
                    corps += if not ok or du_corps == true then 1 else 0
                end
                if corps > 0 or #reste > n * 0.3 then
                    return fin("inchange", string.format("%d pièces sur %d refusées, dont %d du corps", #reste, n, corps))
                end
                log(string.format("apparence : %d vêtement(s) sur %d refusé(s), on continue", #reste, n))
            end
            local ok, pris = appel("VISE::_LOAD_OUTFIT_COLLECTION", "i32->b", coll)
            if not ok or pris ~= true then
                return fin("inchange", "chargement refusé : " .. tostring(pris))
            end
            phase = "chargement"
        elseif phase == "chargement" then
            if J.t > 12 then
                return fin("inchange", "chargement trop long")
            end
            if requete == nil then
                local ok, r = appel("MISC::_GET_APPEARANCE_OF_OUTFIT_COLLECTION", "i32->h", coll)
                if ok and type(r) == "string" and #r == 16 and string.sub(r, 1, 8) ~= string.sub(AUCUN, 1, 8) then
                    requete = r
                end
            end
            if requete == nil then
                return nil
            end
            local ok, pret = appel("MISC::_HAS_OUTFIT_REQUEST_LOADED", "h->b", requete)
            if not ok or pret ~= true then
                return nil
            end
            local ok2, mis = appel("INVENTORY::_APPLY_INVENTORY_ITEM_TO_PED", "h,h,b->b", ped, requete, false)
            if not ok2 or mis ~= true then
                return fin("inchange", "pose refusée : " .. tostring(mis))
            end
            phase, pause = "controle", 0.6
        else
            local bons, n = Tenue.comparer(voulu, Tenue.lire(ped))
            local r = if bons >= n * 0.7 then "ok" else "rate"
            return fin(r, string.format("%d pièces sur %d remises en %.1f s (%s)", bons, n, J.t, r))
        end
        return nil
    end
    return J
end

return Tenue
