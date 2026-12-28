--!strict
-- Gangs, modèles, noms et repaires, extraits de Perpetuity 0.5.12 (https://github.com/wShimp/Perpetuity, licence MIT,
-- (c) 2026 wShimp and Perpetuity contributors ; voir LICENSE-Perpetuity.txt). Fichier produit par extraction.

local Data = {}

Data.GANGS = {
    S4S = {
        nom = "San4San",
        hommes = { "0x9F0F8592F1316C90", "0xAC15C475079DB8C2", "0xB878414F80DF5B42", "0xBC50B64D025B33B9" },
        femmes = { "0x339426C6C267F239" },
        prenoms = { "Jean", "Andre", "Kervens", "Wesley", "Fabrice", "Yves", "Rony", "Wilner", "Frantz", "Marcel", "Jocelyn", "Jude", "Mickael", "Stevens", "Jimmy", "Edner", "David", "Emmanuel", "Anthony", "Michel", "Wilson", "Junior", "Mackenson", "Dany", "Ricardo", "Chris", "Carl", "Fritz", "Jean-Luc", "Patrick", "Marlon", "Luckner", "Samuel", "James", "Wyclef", "Lionel", "Noah", "Jeff", "Jeremie", "Maxime" },
        familles = { "Pierre", "Jean", "Louis", "Joseph", "Charles", "Baptiste", "Michel", "Etienne", "Augustin", "Francois", "Jacques", "Laurent", "Desir", "Saintil", "Philippe", "Toussaint", "Alexis", "Jean-Baptiste", "Paul", "Bonhomme", "Pierre-Louis", "Guillaume", "Noel", "Antoine", "Dumont", "Dorsainvil", "Theodore", "Jean-Pierre", "Denis", "Voltaire", "Delva", "Lafleur", "Belizaire", "Casseus", "Chery", "Moise", "Celestin", "Fleurant", "Edouard", "Dorvil" },
        repaires = {
            { nom = "Illegal Sneaker Trade", x = -995.6, y = 1490.6, z = 5.5 },
            { nom = "JanJak's Garage", x = -1263.9, y = 1202.3, z = 5.5 },
            { nom = "La Perle Trap House", x = -783.2, y = 1707.5, z = 4.8 },
            { nom = "Parlor Apartments", x = -1333.2, y = 699.4, z = 4 },
            { nom = "Sound4Sound Studio", x = -390, y = 1920.5, z = 3.6 },
        },
    },
    M7 = {
        nom = "M7",
        hommes = { "0x3A9068264B217056", "0x6EE1534010E24B98", "0x704825B738D59AD6", "0x738D7DEA1347CCC9" },
        femmes = { "0xE0C62E31266A361A" },
        prenoms = { "Javier", "Mateo", "Cristian", "Luis", "Adrian", "Andres", "Jorge", "Nicolas", "Sebastian", "Marco", "Enrique", "Hector", "Raul", "Emilio", "Julian", "Diego", "Alejandro", "Kevin", "Fabian", "Ruben", "Manuel", "Esteban", "Daniel", "Angel", "Eduardo", "Rafael", "Josue", "Victor", "Oscar", "Pablo", "Ricardo", "Miguel", "Gabriel", "David", "Santiago", "Roberto", "Carlos", "Ivan", "Fernando", "Tomas" },
        familles = { "Rivera", "Mendoza", "Vargas", "Ramos", "Delgado", "Cabrera", "Ruiz", "Medina", "Navarro", "Ortiz", "Cruz", "Serrano", "Guzman", "Morales", "Silva", "Castillo", "Velasquez", "Vega", "Figueroa", "Rojas", "Acosta", "Rosales", "Torres", "Campos", "Herrera", "Gomez", "Soto", "Jimenez", "Padilla", "Salazar", "Pena", "Santana", "Flores", "Molina", "Paredes", "Ponce", "Estrada", "Solis", "Garcia", "Reyes" },
        repaires = {
            { nom = "Nova Auto Junkyard", x = -2473.7, y = -3406.7, z = 9.3 },
            { nom = "Weed Grow", x = -1356, y = 7112.8, z = 32.3 },
        },
    },
    Kingfishers = {
        nom = "Kingfishers",
        hommes = { "0x259B29E87849AFEE", "0x9BF5447492AEEFE2", "0xC6781EFA67D2DAE7" },
        femmes = { "0xE04258F0C2377648" },
        prenoms = { "Levi", "Clay", "Wayne", "Elliott", "Blake", "Luke", "Austin", "Malcolm", "Brandon", "Travis", "Hugo", "Jared", "Seth", "Isaac", "Emmett", "Evan", "Walker", "Leo", "Omar", "Rhett", "Calvin", "Jesse", "Shane", "Dylan" },
        familles = { "Holland", "Mercer", "Miller", "Landry", "Dunn", "King", "Foster", "Santos", "Ford", "Calhoun", "Whitaker", "Campbell", "Moss", "Pierce", "Conrad", "Parker", "Bishop", "Mack", "Porter", "Aguilar", "Baxter", "Holmes", "Roy", "Sawyer" },
        repaires = {
            { nom = "Fishing Shacks", x = -4497.9, y = -4433.2, z = 4.4 },
            { nom = "Manatee Motel", x = -3008.1, y = -4114.9, z = 3 },
            { nom = "Sunrise RV Park", x = -3473.7, y = -4487.4, z = 3 },
        },
    },
    FinalChapter = {
        nom = "Final Chapter",
        hommes = { "0x760B47539CCB62EF", "0x82CE64EDB982F29B", "0xF409F72CEE49EDE6" },
        femmes = { "0x1FBF3726A9B86031" },
        prenoms = { "Cole", "Logan", "Bryce", "Dean", "Tyler", "Aaron", "Jace", "Connor", "Gavin", "Russell", "Alex", "Trevor", "Ethan", "Max", "Kyle", "Derrick", "Brady", "Brian", "Jackson", "Cody", "Jonah", "Zachary", "Roman", "Brent" },
        familles = { "Hale", "Vance", "Hendrix", "Larson", "Hayden", "Ramsey", "Reed", "Ward", "Steele", "Graham", "Higgins", "Knox", "Nolan", "Burke", "Murphy", "Walsh", "Oliver", "Reeves", "Fletcher", "Bradley", "Carver", "Edwards", "Ortiz", "Lane" },
        repaires = {
            { nom = "Biker Hideout", x = -2012.4, y = 3915.4, z = 25.8 },
            { nom = "Farm Fix Meth Lab", x = -1196.8, y = 3721.2, z = 35.4 },
            { nom = "Hog Stars Garage", x = -2763.5, y = 4062.6, z = 23.6 },
            { nom = "Irons Building Supply", x = -3017.3, y = 3963.1, z = 25.4 },
        },
    },
    Kolt = {
        nom = "Kolt & Associates",
        hommes = { "0x28A737E2064ED4DC", "0x575AB5E9B00466E4", "0xBC9FF63ECE77DB3C" },
        femmes = { "0x31409CE62C250BDE" },
        prenoms = { "Grant", "Eli", "Raymond", "Wesley", "Craig", "Thomas", "Victor", "Oscar", "Ryan", "Ben", "Aaron", "Everett", "Louis", "Blake", "Warren", "Mason", "Leo", "Connor", "Everett", "Sean" },
        familles = { "Roth", "Keane", "Weiss", "Lang", "Kingston", "Hoffman", "Decker", "West", "Boyd", "Logan", "Clay", "Bell", "Greer", "Morales", "Grant", "Fields", "Klein", "Archer", "Walsh", "Dunn" },
        repaires = {
            { nom = "Brooks Boatworks", x = -6548, y = 4338.2, z = 3.5 },
            { nom = "June Warehouse", x = -6492.8, y = 3557.9, z = 4.3 },
            { nom = "Kingpin Bowling", x = -6380.4, y = 3215.5, z = 4.2 },
            { nom = "La Cascara Motel", x = -6853.4, y = 3958.9, z = 5.7 },
            { nom = "Stash House", x = -6355.4, y = 4324.6, z = 13.3 },
        },
    },
    Polilla = {
        nom = "La Polilla Negra",
        hommes = { "0x7905F33CCFC2E4E3", "0x99AAB817C549B47E", "0xA7612A347C55134D", "0xB71CA950F8EADFE5", "0xE3A74C7B8720055E" },
        femmes = { "0x9739BBF778300C33" },
        prenoms = { "Daniel", "Joaquin", "Luis", "Nicolas", "Jose", "Mario", "Orlando", "Rafael", "Kevin", "Andres", "Edgar", "Axel", "Saul", "Julio", "Emmanuel", "Hugo", "Mateo", "Oscar", "Abel", "David" },
        familles = { "Vega", "Diaz", "Cruz", "Navarro", "Flores", "Ruiz", "Paz", "Vasquez", "Molina", "Mejia", "Ortiz", "Montes", "Santos", "Salas", "Franco", "Reyes", "Vera", "Bravo", "Soto", "Solis" },
        repaires = {
            { nom = "Palmer Fishing Warehouse", x = -5349.1, y = -3135.2, z = 5.5 },
            { nom = "Watson Bay Safehouse", x = -4569.8, y = -2935.7, z = 0 },
        },
    },
    PTT = {
        nom = "PTT Youngin$",
        hommes = { "0x206AF37D527CB3E0", "0x304BA43AF11FFCD4", "0x344FA2B9A6AEA164", "0x724ABB11BF7F968F", "0x7BF0A84891A9A1CD", "0xCD6D751BA0862BF7", "0xDB2B16EA614DF668" },
        femmes = { "0x2565FF1B35C166F7", "0xBD770653856867A6" },
        prenoms = { "Micah", "Terrence", "Bryce", "Trey", "Darnell", "Terrell", "Roman", "Isaiah", "Elijah", "DeAndre", "Chris", "Corey", "Tyler", "Darius", "Caleb", "Tyrell", "Camden", "Sean", "Malcolm", "Jay" },
        familles = { "Banks", "Wilson", "Jones", "Reed", "Williams", "Ellis", "Parker", "Gaines", "Barnes", "Lawson", "Taylor", "Robinson", "Young", "Pierre", "Wallace", "Blake", "Davis", "Grant", "Brown", "Brooks" },
        repaires = {
            { nom = "Kamar Devon Community Center", x = -1680.6, y = -1968.8, z = 13.6 },
            { nom = "Southside Trap House", x = -1713.2, y = -2158.6, z = 7.5 },
        },
    },
    Guardia = {
        nom = "Guardia Brothers",
        hommes = { "0x3A978560BD62CDE3", "0x47A40FB31D871395", "0xAD1E45F84BBCB6C0" },
        femmes = { "0xD507B1E6ED90A635" },
        prenoms = { "Ivan", "Emilio", "Ruben", "Joel", "Carlos", "Diego", "Fernando", "Juan", "Sebastian", "Luca", "Mario", "Mateo", "Jose", "Gael", "Eric", "Martin", "Cristian", "Alex", "Daniel", "Xavier" },
        familles = { "Ortiz", "Salazar", "Velez", "Morales", "Torres", "Estrada", "Ruiz", "Castro", "Pacheco", "Delgado", "Andrade", "Correa", "Martinez", "Suarez", "Ayala", "Aguirre", "Campos", "Arias", "Blanco", "Rivas" },
        repaires = {
            { nom = "Casa Guardia", x = -1127.6, y = 389.3, z = 8 },
            { nom = "Saber Shipping Facility", x = -1537, y = 579.3, z = 4.4 },
            { nom = "Saber Shipping Yard", x = -1417.7, y = 181.4, z = 3.5 },
        },
    },
}

return Data
