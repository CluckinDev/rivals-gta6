--!strict
-- Banque de noms par gang : s'ajoute aux listes de rivals_data (Perpetuity). Prénoms en un seul mot.
local function mots(s: string): { string }
    return string.split(s, "|")
end

return {
    S4S = { -- Haïtiens de Vice City
        hommes = mots("Ricot|Widens|Jephte|Woodly|Peterson|Kenley|Roodley|Evens|Schneider|Guerdy|Duckens|Lucson|Jameson|Fenel|Gasner|Renel|Mirko|Ralph|Reginald|Clifford|Herve|Gregory|Olivier|Sony|Mano|Bernadin|Dieudonne|Lesly|Ronald|Garry"),
        femmes = mots("Mirlande|Nadege|Guerline|Fabiola|Rose-Laure|Islande|Marjorie|Wideline|Esther|Sabine|Ketly|Daphnee|Carline|Judeline|Myriam|Farah|Lovely|Magalie"),
        familles = mots("Beauvais|Cadet|Destine|Exantus|Fequiere|Germain|Hyppolite|Innocent|Jeudy|Lamothe|Mompremier|Nazaire|Occean|Petit-Frere|Rosemond|Sylvain|Telfort|Valcin|Zephirin|Bien-Aime|Lubin|Metellus|Dorcelus|Prophete|Estime|Joachim|Montas|Romelus|Cenat|Vilsaint"),
        surnoms = { -- selon son caractère
            Cautious = mots("Ti Zombi|Side Door|Chat Mawon|Fade Out|Low Volume|Backstage|Lonbraj|Exit Only"),
            Hotheaded = mots("Piman|Dife|Red Line|Blowout|Kout Fizi|Feedback|Bwa Dife|Cho Cho"),
            Resourceful = mots("Papa Bricole|Plan B|Patch Cord|Ti Malice|Remix|Spare Fuse|Kle Pase|Soundcheck"),
            Loyal = mots("Zanmi|Frere|Bois Dur|Rasin|Encore|Lakou|Konpe|Citadelle"),
            Bold = mots("Gwo Neg|Headliner|Full Volume|Maestro|San Pe|Center Stage|Kok Batay|Main Event"),
        },
    },
    M7 = { -- gang latino, casses et culture
        hommes = mots("Brayan|Wilmer|Elmer|Nelson|Yovani|Edwin|Marlon|Geovany|Ismael|Rigoberto|Ernesto|Gerardo|Ramiro|Salvador|Efrain|Melvin|Osmin|Walter|Darwin|Franklin|Jairo|Leonel|Ramon|Beto|Memo|Ulises|Arturo|Gilberto|Rolando|Isidro"),
        femmes = mots("Yesenia|Marisol|Xiomara|Karla|Yolanda|Araceli|Brenda|Lupe|Wendy|Jacqueline|Rocio|Maritza|Blanca|Iris|Dalia|Reina|Griselda|Belinda"),
        familles = mots("Alvarenga|Bonilla|Cardona|Escobar|Fuentes|Galindo|Henriquez|Iraheta|Landaverde|Menjivar|Orellana|Portillo|Quintanilla|Recinos|Sandoval|Turcios|Umana|Zelaya|Aguilar|Barrera|Contreras|Lozano|Montoya|Osorio|Quiroz|Trujillo|Valdez|Zamora|Argueta|Benitez"),
        surnoms = { -- selon son caractère
            Cautious = mots("Sombra|El Mudo|Huidizo|Gato Pardo|Orejas|Pasos|Tapado|Silencio"),
            Hotheaded = mots("Chispa|Mechas|Machete Kid|Avispa|El Diablito|Redline|Cerillo|Polvora"),
            Resourceful = mots("Tuercas|Tornillo|Junkyard|El Mago|Spare Parts|Ganzua|El Zorro|Hotwire"),
            Loyal = mots("El Compa|Hermano|Perro Fiel|Siete Vidas|Raiz|El Padrino|Carnal|Escudo"),
            Bold = mots("El Gallo|El Siete|Matador|Sin Miedo|Lobo|El Toro|Corona|Pecho"),
        },
    },
    Kingfishers = { -- pêcheurs et trafiquants des Keys
        hommes = mots("Buck|Earl|Dale|Harlan|Skeet|Royce|Virgil|Otis|Wade|Boone|Clint|Merle|Roscoe|Dewey|Lonnie|Randall|Garth|Hank|Tucker|Colt|Gil|Ray|Denny|Rusty|Marlin|Vernon|Curtis|Doyle|Ferris|Lyle"),
        femmes = mots("Darlene|Loretta|Crystal|Tammy|Misty|Raelynn|Bobbie|Charlene|Dixie|Jolene|Marlene|Shelby|Coral|Peggy|Rhonda|Sherry|Wanda|Georgia"),
        familles = mots("Pinder|Albury|Curry|Knowles|Russell|Lowe|Sands|Roberts|Carey|Tate|Hollis|Crabtree|Boggs|Tibbets|Stokes|Hatcher|Gentry|Rigby|Fisk|Purcell|Swain|Weatherford|Yancey|Dockery|Cobb|Haskins|Ledbetter|Mabry|Odom|Tillery"),
        surnoms = { -- selon son caractère
            Cautious = mots("Low Tide|Slack Line|Hermit Crab|Eel|No Wake|Mudfish|Shallow|Backwater"),
            Hotheaded = mots("Hurricane|Barracuda|Fire Coral|Flare Gun|Riptide|Squall|Snapper|Boat Fire"),
            Resourceful = mots("Square Grouper|Tackle Box|Bilge Pump|Duct Tape|Octopus|Jury Rig|Bait and Switch|Sea Fox"),
            Loyal = mots("Anchor|Barnacle|First Mate|Deckhand|Pilot Fish|Old Salt|Mooring|Dock Dog"),
            Bold = mots("Gator|Bull Shark|Captain|Deep Water|Big Marlin|Open Sea|Tarpon|No Lifejacket"),
        },
    },
    FinalChapter = { -- motards
        hommes = mots("Dutch|Axl|Duane|Lars|Rex|Gunnar|Clyde|Butch|Wyatt|Hoyt|Garrett|Vince|Darrell|Kurt|Leland|Mitch|Ricky|Shawn|Terry|Troy|Wes|Dwight|Glenn|Jed|Lester|Norm|Randy|Stan|Todd|Zane"),
        femmes = mots("Roxanne|Stevie|Joanie|Trish|Lorna|Ronnie|Vicky|Brandy|Sheila|Dusty|Billie|Carla|Raven|Scarlett|Tina|Angie|Harley|Mags"),
        familles = mots("Kruger|Maddox|Stroud|Voss|Brandt|Crowe|Draper|Fisk|Garrison|Hobbs|Jessup|Kessler|Lockhart|Mather|Novak|Pike|Quaid|Rourke|Slater|Thorne|Ulrich|Vogel|Wilder|Yates|Zeller|Creed|Tanner|Strickland|Holt|Barlow"),
        surnoms = { -- selon son caractère
            Cautious = mots("Taillight|Side Road|Rearview|Soft Shoulder|Brake Check|Footnote|Detour|Blind Spot"),
            Hotheaded = mots("Road Rash|Backfire|Throttle|Burnout|Molotov|Hot Pipes|Redliner|Short Fuse"),
            Resourceful = mots("Wrench|Ratchet|Zip Tie|Saddlebag|Swap Meet|Rewrite|Spare Tank|Crank"),
            Loyal = mots("Sidecar|Wingman|Patch|Iron Oath|Old Dog|Kickstand|Tail Gunner|Blood In"),
            Bold = mots("No Helmet|Tombstone|Last Page|Wheelie|Iron Mike|Gravedigger|Full Send|Sawtooth"),
        },
    },
    Kolt = { -- hommes d'affaires, côte nord-ouest
        hommes = mots("Preston|Harrison|Sterling|Clifton|Bradford|Spencer|Graham|Desmond|Leonard|Nathaniel|Winston|Reid|Holden|Malcolm|Theodore|Gordon|Russell|Conrad|Philip|Stuart|Alistair|Franklin|Curtis|Neil|Douglas|Marshall|Bennett|Hugh|Clark|Vaughn"),
        femmes = mots("Meredith|Claudia|Vivian|Audrey|Celeste|Diane|Evelyn|Helen|Judith|Katherine|Lorraine|Margot|Natalie|Patricia|Rebecca|Sylvia|Victoria|Whitney"),
        familles = mots("Ashford|Blackwell|Carmichael|Donovan|Ellsworth|Faulkner|Goldman|Hargrove|Irving|Kensington|Langley|Montgomery|Norwood|Pemberton|Quinn|Rothwell|Sinclair|Thornton|Underwood|Vanderberg|Whitlock|Aldridge|Barrington|Crawford|Drummond|Fairchild|Hawthorne|Lockwood|Merritt|Prescott"),
        surnoms = { -- selon son caractère
            Cautious = mots("Fine Print|Escrow|Exit Clause|No Comment|Off the Record|Silent Partner|Gutter Guard|Risk Averse"),
            Hotheaded = mots("Hostile Takeover|Severance|Hot Money|Market Crash|Overheat|Bad Quarter|Red Ink|Bull Market"),
            Resourceful = mots("Loophole|The Fixer|Golden Parachute|Offshore|The Accountant|Side Deal|Tax Shelter|Seven-Ten"),
            Loyal = mots("Company Man|The Associate|Retainer|Lifetime Member|Old Firm|Right Hand|Tenure|The Partner"),
            Bold = mots("All In|Kingpin Jr|High Stakes|Strike|Corner Office|Closing Bid|Big Bonus|Top Floor"),
        },
    },
    Polilla = { -- la Mite noire
        hommes = mots("Leandro|Ignacio|Ezequiel|Lisandro|Adonis|Yadiel|Osvaldo|Reinaldo|Gustavo|Hernan|Ciro|Bautista|Efrain|Fausto|Genaro|Horacio|Jacinto|Lazaro|Maximo|Nestor|Octavio|Porfirio|Renato|Silvio|Teodoro|Uriel|Vicente|Wilfredo|Yahir|Zacarias"),
        femmes = mots("Altagracia|Catalina|Dolores|Esperanza|Fernanda|Graciela|Imelda|Jimena|Leticia|Milagros|Noemi|Pilar|Ramona|Soledad|Teresa|Violeta|Ximena|Yadira"),
        familles = mots("Arroyo|Barrios|Cisneros|Duarte|Espinoza|Farias|Gallardo|Hidalgo|Ibarra|Jaramillo|Leal|Marquez|Nieto|Ochoa|Palacios|Quintero|Rangel|Sepulveda|Tovar|Urbina|Villalobos|Yanez|Zapata|Avila|Becerra|Cordero|Escalante|Loera|Mora|Rincon"),
        surnoms = { -- selon son caractère
            Cautious = mots("Cocoon|Capullo|Lights Off|El Callado|Dust Wing|Sin Luz|Closed Wing|Penumbra"),
            Hotheaded = mots("Candela|Into the Flame|Farol|Brasa|Burnt Wing|Flicker|Incendio|Matchstick"),
            Resourceful = mots("Larva|Night Shift|Dos Caras|Silk Thread|Camuflaje|New Skin|Lamplighter|El Sastre"),
            Loyal = mots("Santo Negro|Porch Light|Luto|Vela|Velorio|El Devoto|Same Flame|Juramento"),
            Bold = mots("Black Moth|Eclipse|Calavera|Full Moon|Ala Grande|Medianoche|El Sepulcro|Broad Daylight"),
        },
    },
    PTT = { -- jeunes des quartiers sud
        hommes = mots("Jaquan|Kendrick|Marquis|Tavaris|Quavion|Jalen|Zaire|Khalil|Deshawn|Rashad|Tremaine|Lavonte|Keyshawn|Demetrius|Javaris|Montrell|Devonte|Tyrese|Kymani|Amari|Jamari|Xavion|Trayvion|Dontae|Rodney|Jermaine|Kelvin|Antwan|Cedric|Marquez"),
        femmes = mots("Aaliyah|Shanice|Ebony|Tiana|Destiny|Imani|Kiara|Latoya|Nyla|Precious|Raven|Shaniqua|Tamika|Zaria|Jasmine|Diamond|Kenya|Amaya"),
        familles = mots("Gibson|Mosley|Hightower|Beasley|Coleman|Dawson|Everett|Fuller|Goodwin|Hawkins|Ivory|Jenkins|Kendrick|Lattimore|McCray|Nesbitt|Outlaw|Pettway|Rolle|Simmons|Tillman|Upshaw|Vickers|Whitfield|Culmer|Ferguson|Bethel|McPhee|Poitier|Strachan"),
        surnoms = { -- selon son caractère
            Cautious = mots("Hall Pass|Airplane Mode|Backpack|Lil Shadow|Skip Day|Back Row|Read Receipt|Tiptoe"),
            Hotheaded = mots("Hot Cheetah|Lil Trouble|Detention|All Caps|Buzzer|Lil Menace|Crash Out|Firecracker"),
            Resourceful = mots("Lil Hustle|Homework|Cheat Code|Side Quest|Burner Phone|Lil Tax|Extra Credit|Plug"),
            Loyal = mots("Day One|Lil Bro|Group Chat|Ride or Die|Same Block|Sixth Man|Big Cuz|Ten Toes"),
            Bold = mots("No Cap|Main Character|Fast Break|Showtime|Big Flex|Buzzer Beater|Lil King|Front Row"),
        },
    },
    Guardia = { -- frères cubains, docks et transport
        hommes = mots("Yoel|Lazaro|Osmany|Yunior|Reinier|Alexei|Orestes|Humberto|Evelio|Rogelio|Armando|Nelson|Raudel|Yosvany|Michel|Dariel|Ariel|Leonardo|Camilo|Eliecer|Felipe|Gerardo|Heriberto|Justo|Leandro|Norberto|Pedro|Ramiro|Tito|Wilfredo"),
        femmes = mots("Yamila|Odalys|Mayelin|Caridad|Dayana|Yanet|Barbara|Lissette|Mercedes|Niurka|Oneida|Regla|Tamara|Yuliet|Zoila|Marilyn|Hilda|Amparo"),
        familles = mots("Alfonso|Batista|Cespedes|Dominguez|Echevarria|Fajardo|Garriga|Hernandez|Izquierdo|Lezcano|Machado|Naranjo|Otero|Prieto|Quesada|Rodriguez|Sardinas|Travieso|Urrutia|Valdes|Yero|Zayas|Abreu|Betancourt|Cardenas|Escalona|Fundora|Milian|Perdomo|Socarras"),
        surnoms = { -- selon son caractère
            Cautious = mots("Stowaway|Night Freight|False Bottom|Sin Ruido|Low Cargo|Bajo Perfil|Blank Manifest|Marea Baja"),
            Hotheaded = mots("Fosforo|Cafe Cargado|Habanero|El Ciclon|Overload|Boiler|Mecha Corta|Diesel"),
            Resourceful = mots("Customs|Forklift|Skeleton Key|El Invento|Padlock|Double Stamp|El Mecanico|Doble Nueve"),
            Loyal = mots("Hermanito|El Primo|Anchor Chain|Sangre|Little Brother|Compadre|El Guardian|Ballast"),
            Bold = mots("Black Label|Malecon|El Duro|El Guapo|Heavy Lift|Habano|Gran Jefe|Puerto Grande"),
        },
    },
} :: { [string]: { hommes: { string }, femmes: { string }, familles: { string }, surnoms: { [string]: { string } } } }
