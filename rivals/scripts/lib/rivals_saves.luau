--!strict
-- Rivaux propres à chaque sauvegarde du jeu. Le module natif (src/rivals.c) dit quel emplacement est chargé ou
-- enregistré ; ici, on range une copie des rivaux par emplacement, et on la reprend au chargement.
-- S'y ajoute la liste « courant » : les derniers rivaux connus. Une sauvegarde jamais vue commence une nouvelle partie, sans
-- rivaux. Au sein d'une même partie (Etat.partie), charger une sauvegarde plus ancienne ne fait perdre personne (Rules.reunir) ; un rival tué depuis cette sauvegarde y est de nouveau vivant.
-- Aucun appel au jeu : `lire(clé)` et `ecrire(clé, valeur)` viennent de l'appelant (vise.storage, 64 Ko en tout).

local Saves = {}

local PLAFOND = 34000 -- octets estimés ; au-delà, les emplacements inactifs sont allégés

export type Message = {
    log: boolean, loads: number, slot: string, version: number, commits: number, wslot: string, wversion: number,
    card: boolean?, -- la bulle au survol de la carte est disponible
}

local function poids(etat: any): number
    local n = 150
    for _, p in etat.gens do
        n += 330 + (if type(p.tenue) == "string" then #p.tenue else 0)
    end
    return n
end

function Saves.creer(lire: (string) -> any, ecrire: (string, any) -> boolean, log: (string) -> ())
    local S = {}
    local chargements: number? = nil
    local enregistrements = 0

    local function index(): any
        local i = lire("index")
        return if type(i) == "table" then i else {}
    end

    local function alleger(i: any, garder: string)
        local total = 0
        local liste = {}
        for nom, f in pairs(i) do
            total += f.poids
            if nom ~= garder then
                table.insert(liste, nom)
            end
        end
        table.sort(liste, function(a, b)
            return i[a].ordre < i[b].ordre
        end)
        -- D'abord les simples survivants, puis les apparences ; les plus anciens emplacements en premier.
        for k = 1, 2 * #liste do
            if total <= PLAFOND then
                return
            end
            local nom = liste[(k - 1) % #liste + 1]
            local f = lire("s." .. nom)
            if type(f) == "table" and type(f.etat) == "table" and type(f.etat.gens) == "table" then
                local gens = {}
                for _, p in f.etat.gens do
                    if k > #liste then
                        p.tenue = nil
                    end
                    if p.rang > 0 then
                        table.insert(gens, p)
                    end
                end
                f.etat.gens = gens
                total -= i[nom].poids
                i[nom].poids = poids(f.etat)
                total += i[nom].poids
                ecrire("s." .. nom, f)
            end
        end
    end

    local function ranger(nom: string, version: number, etat: any)
        local i = index()
        local ordre = 0
        for _, f in pairs(i) do
            ordre = math.max(ordre, f.ordre)
        end
        i[nom] = { poids = poids(etat), ordre = ordre + 1 }
        alleger(i, nom)
        if ecrire("s." .. nom, { version = version, etat = etat }) and ecrire("index", i) then
            log(string.format("partie enregistrée (%s, version %d) : %d personne(s) retenue(s)", nom, version,
                #etat.gens))
        else
            log("rivaux NON enregistrés pour " .. nom)
        end
    end

    S.ranger = ranger

    local function reprendre(nom: string, version: number): any
        local f = lire("s." .. nom)
        if type(f) ~= "table" then
            log("partie chargée (" .. nom .. ") : aucun rival connu")
            return {}
        end
        log(string.format("partie chargée (%s, version %d ; rivaux de la version %s)", nom, version,
            tostring(f.version)))
        return f.etat
    end

    -- Rend l'état brut à reprendre ({} : partie sans rivaux), ou nil si rien n'a été chargé.
    function S.message(m: any, etat: any): any
        if type(m) ~= "table" or type(m.loads) ~= "number" or type(m.commits) ~= "number" then
            return nil
        end
        local premier = chargements == nil
        if premier then
            enregistrements = m.commits
        elseif m.commits ~= enregistrements and m.wslot ~= "" then
            enregistrements = m.commits
            ranger(m.wslot, m.wversion, etat)
        end
        if m.loads ~= (chargements or 0) and m.slot ~= "" then
            chargements = m.loads
            return reprendre(m.slot, m.version)
        end
        chargements = m.loads
        if premier and m.log == false then
            -- Journal illisible : on suppose la dernière partie enregistrée.
            local dernier: string? = nil
            local i = index()
            for nom, f in pairs(i) do
                if dernier == nil or f.ordre > i[dernier :: string].ordre then
                    dernier = nom
                end
            end
            if dernier ~= nil then
                log("sauvegarde chargée inconnue : la plus récente est supposée")
                return reprendre(dernier, 0)
            end
        end
        return nil
    end
    return S
end

return Saves
