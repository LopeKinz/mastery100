import Foundation

/// The words that `WishReader` knows, small and without accents. The network behind it has learnt with them, so whoever
/// changes some trains it anew (tools/wish/train.py) and sees in tools/logic/run.sh whether it has become better.
extension WishReader {
    struct Word: Sendable {
        let label: String
        /// Phrases, word by word; "aim*" stands for everything that begins with "aim".
        let phrases: [[Substring]]
        var weights: [Bar: BuildWish.Weight] = [:]
        var trait: String?
        /// Slots that can be ruled out as a whole. "With a grip" says nothing: every build has one if it helps.
        var slots: [String] = []
        /// But a laser or an optic is asked for.
        var canAsk = false
        /// Welcome if the weapon has such a part.
        var bonus: String?
        /// Ruled out by these words, although no "no" stands before them.
        var bans: String?

        init(_ label: String, _ phrases: [String], weights: [Bar: BuildWish.Weight] = [:], trait: String? = nil, slots: [String] = [], canAsk: Bool = false, bonus: String? = nil, bans: String? = nil) {
            self.label = label
            self.phrases = phrases.map { $0.split(separator: " ") }
            self.weights = weights
            self.trait = trait
            self.slots = slots
            self.canAsk = canAsk
            self.bonus = bonus
            self.bans = bans
        }

        /// It names a part and not what the weapon should be good at.
        var isPart: Bool { trait != nil || !slots.isEmpty }
    }

    static let words: [Word] = [
        Word("fast to aim", ["ads", "ads speed", "ads time", "ads fast*", "fast* ads", "quick* ads", "schnell* ads", "fast* to ads", "quick* to ads", "aim* speed", "aim* down sight* speed", "fast* handling", "sprint to fire*", "schnell* visier*", "schnell* im visier", "schnell* ins visier", "slow ads", "slow aim*", "ads* slow*", "ads is slow", "ads is so slow", "ads is too slow", "langsam* visier*", "zielt zu langsam", "forever to aim", "zielen dauert*", "handhabung", "swap speed", "zielzeit*", "zu spat oben", "schneller oben", "im visier bin", "schnell* anleg*", "snap*", "aim* so slow", "aims fast*", "ads muss schnell sein", "quick scop*", "aim fast*", "fast* aim*", "quick* aim*", "aim* quick*", "aim* down", "quick* to aim", "fast* to aim", "schnell* ziel*", "schnell* anvis*", "schnell* zu ziel*", "anvisier*", "handling", "quickscop*"], weights: [.handling: .most]),
        Word("fast on your feet", ["movement", "mobility", "mobil*", "move fast*", "run fast*", "speed", "strafe*", "strafing", "beweglich*", "laufen", "tempo", "lauftempo", "geschwindigkeit*", "schnell* laufen", "schnell* beweg*", "slide*", "sliding", "sliden", "jump shot*", "run around*", "move with it", "light", "lighter", "leicht", "renne", "rennen", "run* faster", "running faster", "schneller renn*", "run* circles", "davonrennen", "fly across*", "flussig*", "bewegung*", "light weapon", "lightweight", "leichte waffe", "leichtgewicht*"], weights: [.mobility: .most]),
        Word("fast", ["fast", "faster", "zugig*", "too sluggish", "zu trage", "feels slow", "feels heavy", "zu lahm", "run* and gun*", "zackig*", "too slow", "so slow", "zu langsam", "so langsam", "too heavy", "zu schwer", "so schwer", "short barrel*", "kurz* lauf", "quick*", "rush*", "aggressi*", "agile", "schnell*", "flink*", "flott*", "wendig*"], weights: [.mobility: .most, .handling: .most]),
        Word("steady", ["steady", "stable", "stability", "recoil", "kick*", "sway*", "shak*", "wackel*", "schwank*", "verzieh*", "springt zu viel", "zieht nach oben", "zieht zu stark nach oben", "nach oben zieht", "nach oben weg", "nach oben zieh*", "climbs", "jumps all over*", "bounc*", "go everywhere", "straight", "zuck*", "scheunentor*", "sauber treffen", "gut treffe*", "hit anything", "what i aim at", "bullets go", "kugeln auch da landen", "treffe nichts", "treff nichts", "treffe nicht*", "cant hit*", "cant aim", "cant control*", "nicht kontrollier*", "nicht zielen", "shots to land",
                        "control", "controllable", "easy to control", "leicht zu kontrollier*", "accura*", "precis*", "laser beam*", "laserbeam*", "laser accura*", "like a laser*", "wie ein laser*", "ruhig*", "stabil*", "ruckstoss*", "genau", "genauer", "genauigkeit", "prazis*", "kontrollier*", "kontrolle", "treffsicher*"], weights: [.accuracy: .most]),
        Word("mounted", ["mount*", "aufgelegt*", "auflegen"], weights: [.accuracy: .most, .range: .important]),
        Word("close range", ["close range*", "short range*", "close quarter*", "close combat", "close", "near", "small* map*", "tight*", "cqb", "cqc", "point blank", "nah", "nahkampf*", "nahe", "hallway*", "corridor*", "inside buildings", "in* their face", "tiny map*", "winzig* karte*", "winzig* map*", "eng* flur*", "eng* raum*", "eng* gass*", "hauserkampf*", "raume saubern", "um die ecke", "kurz* distanz*", "kurz* reichweite*", "kurz* entfernung*", "klein* map*", "klein* karte*", "eng* map*", "eng* karte*"], weights: [.handling: .most, .mobility: .important]),
        Word("medium range", ["mid* range*", "medium range*", "medium distance*", "mittler* distanz*", "mittler* reichweite*", "mittler* entfernung*"], weights: [.range: .important, .accuracy: .important, .handling: .important]),
        Word("long range", ["long range*", "long distance*", "bullet speed", "bullet velocity", "long barrel*", "lang* lauf", "range", "far", "far away", "distance*", "longshot*", "open field*", "lane*", "sightline*", "across the map", "end of the map", "far away", "uber* map*", "weit schiess*", "weit weg", "snipe", "sniping", "snipen", "fernkampf*", "lang* wege", "pick people off", "big* map*", "large* map*", "open map*", "reichweite*", "weit", "weite", "distanz*", "entfernung*", "gross* map*", "gross* karte*", "offen* map*", "offen* karte*"], weights: [.range: .most, .accuracy: .important]),
        Word("from the hip", ["hipfire*", "hip fire*", "from the hip", "hufte", "huftfeuer"], weights: [.handling: .most, .accuracy: .important]),
        Word("damage", ["damage", "dmg*", "power*", "hard hitting", "hit* hard*", "hit* like*", "melt*", "shred*", "one shot*", "one tap*", "two tap*", "2 tap*", "kill* fast*", "kill* quick*", "kill* people fast*", "schnell* toten", "strong*", "punch*", "deadly", "firepower*", "feuerkraft*", "wumms*", "bumms*", "reinhau*", "haut rein", "haut richtig rein", "weh tun", "wehtun", "todlich*", "hurt", "hurts", "umfallen", "go down", "too weak", "zu schwach", "watteball*", "one dude", "einem schuss", "zwei schuss", "ttk", "schaden", "durchschlag*", "stark*", "wucht*"], weights: [.damage: .most, .range: .important]),
        Word("balanced", ["balanced", "allround*", "all round*", "versatile", "ausgewogen*", "ausgeglichen*", "vielseitig*"], weights: BuildMaker.Style.balanced.weights),
        Word("suppressor", ["suppress*", "supress*", "surpress*", "suppres*", "silenc*", "quiet*", "silent*", "stealth*", "schalld*", "schald*", "schallged*", "schalli*", "supp", "not loud", "too loud", "krach", "hear nothing", "being heard", "mich einer hort", "see* me on*", "invisible on*", "ist * laut", "no noise", "nicht laut", "zu laut", "kein larm", "undetected", "off the radar", "off the minimap", "not on the minimap", "dont show* on the minimap", "dont show* on radar", "dont show* up on*", "nicht auf der minimap", "nicht auf dem radar", "nicht auf der karte", "leise*", "lautlos*", "heimlich*", "gedampft*", "sneak*", "ninja", "stay hidden", "schleich*", "unentdeckt*"], trait: "suppressor"),
        Word("scope", ["scope*", "zoom*", "acog*", "optic* with zoom*", "sight* with zoom*", "visier* mit zoom*", "visier* mit vergrosser*", "vergrossernd* visier*", "magnif*", "zielfernro*", "zf", "vergrosser*"], trait: "scope"),
        Word("bipod", ["bipod*", "zweibein*"], trait: "bipod"),
        Word("large magazine", ["big* mag*", "large* mag*", "extended mag*", "extend* mag*", "big* clip*", "large* clip*", "out of ammo", "out of bullets", "huge mag*", "riesen* mag*", "tiny mag*", "mini mag*", "winzig* mag*", "magazin leer", "reload every*", "many rounds", "have to reload", "want to reload", "wanna reload", "hate reload*", "hate to reload", "never reload*", "without reload*", "no reload*", "standig nachladen", "dauernd nachladen", "nie nachladen", "nicht nachladen", "oft nachladen",
                               "auf nachladen", "immer leer", "mag* zu klein*", "mag* too small*", "mag* ist zu klein*", "mag* is too small*", "erweitert* mag*", "more ammo", "more rounds", "more bullets", "mehr kugeln", "mehr patronen", "viel* kugeln", "viel* schuss", "drum*", "gross* mag*", "mehr munition", "viel munition", "mehr schuss", "trommel*"], trait: "large-magazine"),
        Word("launcher", ["grenade launcher*", "underbarrel launcher*", "underbarrel grenade*", "unterlauf granat*", "launcher*", "grenade*", "granat*", "werfer*", "noob tube*", "tube*"], trait: "launcher"),
        Word("thermal scope", ["thermal scope*", "thermal optic*", "thermal sight*", "thermal*", "warmebild*"], trait: "thermal"),
        Word("akimbo", ["akimbo", "dual wield*", "beidhandig*"], trait: "akimbo"),
        Word("visible laser", ["visible laser*", "visable laser*", "sichtbar* laser*", "laser darf ruhig leuchten", "laser everybody can see*"], trait: "visible-laser"),
        Word("no visible laser", ["invisible laser*", "hidden laser*", "unsichtbar* laser*", "laser* not visible*", "laser* but not visible*", "laser* is not visible*", "laser* that is not visible*", "laser* only if it is not visible*", "not see my laser*",
                                  "laser* nicht sichtbar*", "laser* aber nicht sichtbar*", "laser* der nicht sichtbar*", "laser* nicht sehen", "laser* soll nicht zu sehen*", "laser* ja aber unsichtbar*", "laser* unsichtbar*", "laser* sieht jeder",
                                  "see* my laser*", "laser gives me away", "hide* my laser*", "hide* the laser*", "laser* invisible*", "laser is fine as long as nobody sees*"], bans: "visible-laser"),
        Word("laser", ["laser*", "laser sight*", "lazer*", "lasr"], slots: ["laser"], canAsk: true),
        Word("", ["zu stark*", "muzzle flash*", "muzzle brake*", "compensator*", "mundungsfeuer*", "mundungsbremse*", "scope glint*", "reflexion*", "leicht zu*", "easy to use"]),
        Word("optic", ["optic*", "sight*", "red dot*", "red dot scope*", "reflex*", "reflex scope*", "holo*", "holo* scope*", "visier*", "optik*", "rotpunkt*"], slots: ["optic"], canAsk: true),
        Word("muzzle", ["muzzle*", "mundung*"], slots: ["muzzle"]),
        Word("barrel", ["barrel*", "lauf"], slots: ["barrel"]),
        Word("grip", ["grip*", "griff*"], slots: ["underbarrel", "rear-grip"]),
        Word("underbarrel", ["underbarrel*", "under barrel*", "foregrip*", "fore grip*", "vordergriff*", "unterlauf*"], slots: ["underbarrel"]),
        Word("rear grip", ["rear grip*", "pistol grip*", "hintergriff*"], slots: ["rear-grip"]),
        Word("magazine", ["mag", "mags", "magazin*"], slots: ["magazine"]),
        Word("stock", ["stock*", "schaft*", "schulterstutz*"], slots: ["stock"]),
        // An attachment of that name takes the stock off. An empty slot would leave it on.
        Word("no stock", ["no stock*", "without a stock", "without stock*", "stockless", "ohne schaft*", "ohne schulterstutz*", "kein* schaft*", "kein* schulterstutz*"], bonus: "no-stock"),
        Word("iron sights", ["iron sight*", "ironsight*", "irons", "kimme*"], slots: ["optic"]),
        Word("apex", ["apex*"], slots: ["apex"]),
        // No bar says how fast a weapon reloads, so this is no wish for a fast one.
        Word("", ["reload speed", "reload time", "fast* reload*", "quick* reload*", "schnell* nachlad*", "schnell* nachzuladen"])
    ]
    static let groups: [(id: String, phrases: [[Substring]])] = [
        ("ar", ["assault rifle*", "sturmgewehr*", "ar"]), ("smg", ["smg*", "submachine*", "maschinenpistole*", "mp"]), ("shotgun", ["shotgun*", "schrotflinte*", "flinte*"]), ("lmg", ["lmg*", "machine gun*", "maschinengewehr*", "mg"]),
        ("marksman", ["marksman*", "dmr*", "prazisionsgewehr*"]), ("sniper", ["sniper*", "scharfschutz*"]), ("pistol", ["pistol*", "handgun*", "revolver*"])
    ].map { ($0.0, $0.1.map { $0.split(separator: " ") }) }

    static let no: Set = ["no", "not", "non", "nope", "zero", "couldnt", "without", "never", "neither", "dont", "doesnt", "isnt", "arent", "wont", "cant", "cannot", "shouldnt", "avoid", "remove", "exclude", "skip", "hate", "hated", "goes", "banned", "forbidden", "except", "than", "off",
                                  "ohne", "kein", "keine", "keinen", "keinem", "keiner", "keins", "keinerlei", "nicht", "nichts", "nix", "null", "nie", "niemals", "nein", "nee", "tabu", "verboten", "weder", "ausser", "statt", "anstatt", "anstelle", "verzicht", "verzichte", "verzichten", "hasse", "weg", "runter", "raus", "rid", "dislike", "weglassen", "weglasst", "entferne", "entfernen", "entfernt", "rarely", "selten", "replace", "swap", "ersetze", "ersetz", "tausch", "tausche"]
    /// These go on over an "and": "I don't want a scope and a laser".
    static let lasting: Set = ["without", "ohne", "dont", "wont", "cant", "cannot", "avoid", "remove", "exclude", "hate", "hasse"]
    /// Said with a "no", but none: "no doubt", "not only fast", "why not", "not fast enough".
    static let idioms: Set = ["problem", "doubt", "zweifel", "idea", "question", "frage", "decide", "entscheiden", "only", "just", "nur", "bloss", "know", "clue", "ahnung", "plan", "worries", "special", "fancy", "besonderes"], why: Set = ["why", "warum", "wieso"], enough: Set = ["enough", "genug"], must: Set = ["must", "muss"]
    static let praise: Set = ["nice", "good", "great", "fine", "ok", "okay", "cool", "perfect", "gut", "super", "schon", "toll", "perfekt", "gern", "gerne"]
    /// Two of them take each other back: "not without a suppressor".
    static let without: Set = ["without", "ohne"]
    /// "Don't remove the suppressor" keeps it.
    static let denials: Set = ["dont", "doesnt", "never", "not", "cant", "cannot", "wont", "nicht", "nie", "niemals"], off: Set = ["remove", "off", "away", "rid", "drop", "lose", "ditch", "kill", "skip", "exclude", "weg", "runter", "raus", "ab", "weglassen", "entferne", "entfernen"]
    static let dislike: Set = ["suck", "sucks", "trash", "garbage", "useless", "annoying", "annoys", "nervt", "nerven", "mull", "mist", "scheisse", "quatsch", "nutzlos", "unnotig", "find", "finde", "stort", "ruin", "ruins", "waste", "blocks", "steals", "klaut", "noobs", "cowards", "feiglinge"]
    static let losing: Set = ["losing", "lose", "loss", "sacrificing", "hurting", "hurt", "cost", "costs", "costing", "kill", "verlieren", "verlust", "einbussen", "einzubussen", "opfern", "kostet"]
    /// "Range doesn't matter", "Reichweite ist egal": no wish, and nothing is ruled out either.
    static let idle: Set = ["egal", "unwichtig", "unimportant", "irrelevant", "whatever", "idc", "wurscht", "wurst", "optional", "zweitrangig", "nebensachlich", "flexibel", "flexible"], care: Set = ["care", "cares", "matter", "matters", "important", "wichtig", "interessiert", "problem", "mind", "rolle", "stort", "schlimm", "priority", "difference", "unterschied", "aus"]
    /// "Recoil is fine": there is no need to work on it.
    static let content: Set = ["fine", "ok", "okay", "passt", "reicht"]
    /// Nobody wishes for these. "No sway" and "not too slow" ask for the opposite, and that is what they stand for among the words above.
    static func isEvil(_ word: String) -> Bool { ["too", "so", "zu"].contains(word) || ["recoil", "kick", "sway", "shak", "ruckstoss", "wackel", "schwank", "verzieh", "slow", "langsam", "reload", "nachlad"].contains(where: word.hasPrefix) }
    /// The same for words that only mean something with a "no": "nothing heavy", "nicht auf dem Radar".
    static let opposites: [(words: [String], label: String)] = [(["slow", "langsam", "sluggish", "lahm", "heavy", "schwer"], "fast"), (["loud", "laut", "noisy", "radar", "minimap", "hear", "horen"], "suppressor")]
    /// Between "I don't care" and what it is about.
    static let about: Set = ["about", "if", "how", "whether", "for", "wie", "ob", "um", "was"]
    static let or: Set = ["or", "nor", "oder", "noch"], and: Set = ["and", "und"], with: Set = ["with", "mit"], articles: Set = ["a", "an", "the", "any", "some", "ein", "eine", "einen", "einem", "einer", "der", "die", "das", "den"]
    /// A new thought begins: a "no" before it does not reach further.
    static let breaks: Set = ["but", "however", "aber", "sondern", "doch"]
    /// So does one that is said without a comma: "I can't aim so give me a scope". The first ones not right behind a "no": "not so loud", "don't give me a scope".
    static let opens: Set = ["so", "give", "make", "put", "just", "also", "irgendwas", "nur", "einfach"], starts: Set = ["because", "cuz", "cause", "since", "maybe", "weil", "deshalb", "deswegen", "darum", "vielleicht", "gib", "mach"]
    /// Words that add nothing. Only if a "no" stands among them and nothing else does it belong to the word before:
    /// "scope is not needed" rules it out, "suppressor so I don't show up on radar" does not.
    static let fillers: Set = [
        "i", "we", "you", "it", "its", "is", "are", "be", "this", "that", "them", "one", "do", "to", "for", "me", "my", "at", "all", "really", "actually", "need", "needs", "needed", "necessary", "required", "want", "wanted", "wants", "use", "used", "using",
        "have", "having", "like", "please", "thanks", "thank", "either", "too", "anymore", "on", "there", "here", "would", "should", "will", "must", "yes",
        "ich", "wir", "man", "er", "sie", "es", "mir", "mich", "uns", "ist", "sind", "sein", "wird", "werden", "brauch", "brauche", "brauchen", "braucht", "gebraucht", "will", "wollen", "mag", "mochte", "muss", "mussen", "soll", "sollen", "haben", "habe",
        "kann", "konnen", "can", "could", "so", "very", "super", "spielt", "spielen", "has", "hell", "auf", "fall", "macht", "komm", "komme", "klar", "anfangen", "say", "way", "makes", "sense", "also", "damit", "eher", "jedenfalls", "vollig", "taugen", "treffe", "treff", "zwingend", "notig", "benotigt", "erforderlich", "bitte", "danke", "unbedingt", "gar", "auch", "mehr", "dabei", "drauf", "dran", "drin", "rein", "dafur", "eigentlich", "wirklich", "sehen", "sichtbar", "nutzen", "benutzen", "verwenden", "ja"
    ]
    /// Everyday words that are one letter away from a wish.
    static let familiar: Set = ["wenig", "weniger", "wenigen", "schade", "schafft", "schaffen", "schaffe", "werfen", "laufend", "launched", "precious", "sniper"]
    /// "Recoil? I can control it": then there is no need to work on it.
    static let settled: [[Substring]] = ["i can control*", "i can handle*", "i can deal with", "kann ich kontrollier*", "komm* ich klar", "kannst du vergessen", "darf dauern", "can be trash", "im griff"].map { $0.split(separator: " ") }
    static let forget: Set = ["forget", "vergessen", "vergiss"]
    /// Words of weapon names that also mean something else.
    static let everyday: Set = ["type", "burst", "edge", "carbon", "signal"]
}
