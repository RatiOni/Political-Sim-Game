extends SceneTree

## No real politician's name, or a thin copy of one, among the world's people
## (18 November review, W9). The list is the names W9 replaced; check a new
## world leader against real office-holders before adding it.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const REPLACED := [
	"Helmar Kolberg", "Rudolf Scharfen", "Klaus Kinkelmann", "Angelika Merz", "Jost Fischbach", "Theo Waigand",
	"Manfred Kanther", "Hans Genschow", "Volker Rühland", "Günter Rexrath", "Sabine Leuthold",
	"King Fahad bin Azhar", "Prince Faisal bin Azhar", "Prince Nayef bin Azhar", "Prince Saud bin Azhar",
	"Prince Sultan bin Azhar", "Salman al-Awdi", "Rafiq Harbani", "Hassan Nasri", "Michel Aounel",
	"Walid Jumbali", "Fouad Sinyar", "Michel Murrani", "Faris Bouezi", "Mohsen Dallal", "Marwan Hamadi",
	"Bahij Tabbari", "Elias Hrawani", "Rinat Akhmed", "Leonid Kravets", "Jonathan Maybury", "Anthony Blakeley",
	"Patrick Ashdale", "Alan Skerritt", "Kenneth Clarkson", "Michael Howell", "Douglas Hurst",
	"Malcolm Rifkind-Hale", "Michael Hesketh", "Peter Lilleyman", "William Calloway", "Newell Gingrey",
	"Ross Perrin", "Robert Rubens", "Janet Renner", "Warren Christophe", "William Perrault", "Ron Browning",
	"Abner Mikvane", "Andreas Papadrev", "Kostas Simitel", "Dora Bakoyan", "Yannis Stournar", "Akis Tsochan",
	"Theodor Pangalos", "Admiral Evangelos Venar", "Nikos Dendrias", "Konstantin Mitselos", "Jiang Zhemin",
	"Zhu Rongjian", "Li Pengfei", "Wu Yimei", "Wei Jingshan", "Liu Zhongqi", "Tao Sijun", "Qian Qichang",
	"General Chi Haotang", "Wu Yilan", "Xiao Yangdi", "Vazgen Sarkisyan", "Narek Pashayan", "Gagik Tsarukov",
	"Tigran Sargsov", "Robert Kocharyev", "Edvard Nalbandov", "General Seyran Ohanov", "Ara Babloyan",
	"Hrant Vardanov", "Levon Terzian", "Sadun al-Ilmari", "Masud Barzanji", "Ahmad Chalabri", "Hikmat Mizbani",
	"Watban Ibrahimi", "Tariq Azizi", "General Ali Hassani", "Shabib Maliki", "Nils Usak", "Guntis Ulmanis",
	"Valdis Dombra", "Maris Kucin", "Sandra Kalnite", "Artis Pabrik", "Krisjan Karin", "Janis Bord",
	"Dom Mintavel", "Karmenu Borgat", "Daria Galeno", "Edwin Sciclar", "Manuel Mallon", "Georg Vellan",
	"Carmel Abelo", "Chris Cardonel", "Owen Bonnici", "Lorenzo Muscara", "Ingvald Carlsen", "Carl Bildmark",
	"Olof Johanning", "Bengt Westerling", "Ian Wachtel", "Göran Persmark", "Laila Freivald", "Lena Hjelmstad",
	"Björn Sydal", "Anna Lindqvist", "Thomas Bodin", "Okan Demirel", "Omar al-Sabah", "Sheikh Ahmad Jarbat",
	"Riyad Hijazi", "Adel Safari", "General Ali Mamlouk", "Faisal Mekdani", "General Fahd Fraij", "Najm Ahmadi",
	"Ion Iliescar", "Emil Constantel", "Corneliu Coposan", "Vadim Tudorescu", "Mugur Isarel", "Victor Ciorbea",
	"Teodor Melescan", "Gavril Dejeu", "Radu Vasilache", "Valeriu Stoica", "Timur Kulibek", "Serik Akhmetov",
	"Mukhtar Ablaev", "Nurtai Baisarin", "Kassym Tokaev", "General Mukhtar Altynbek", "Askar Maminov",
	"Ilkin Aliyar", "Rasul Guliyev", "Ali Karimli", "Isa Gamberli", "Samir Sharifov", "Ramil Usubov",
	"Elmar Mammadli", "General Safar Abiyev", "Shahin Mustafayev", "Fikrat Mammadov", "Heydar Aliyar",
	"Islom Karimbek", "Rustam Inoyatov", "Gulnora Saidova", "Abdurahim Pulatov", "Rustam Azimov",
	"Zokir Almatov", "Abdulaziz Kamilov", "General Rustam Ahmedov", "Shavkat Mirzaev", "Jacques Charolais",
	"Lionel Jospin-Marat", "Jean-Marc Lepontier", "Valère Giscourt", "Alain Juppenet", "Charles Pascal",
	"Hervé Charette", "Charles Milloux", "Jean Arthaud", "Jacques Toubel", "François Mittenard",
	"Saparmurat Kassymov", "Yerlan Idrisov", "Andrei Lukashov", "Colonel Viktor Shan", "Sergei Martov"
]


static func _text() -> String:
	var content := ContentRepository.load_all()
	return JSON.stringify([content["catalogs"], content["countries"], content["lore"]])


func _initialize() -> void:
	var t = TestSupportScript.new()
	var text := _text()
	var left := []
	for name in REPLACED:
		if text.contains(name):
			left.append(name)
	t.equal(left, [], "none of the replaced names is left in the content")
	t.truth(text.contains("Walter Brannigan") and text.contains("Helmar Steinau"), "and their replacements are there")
	t.truth(text.length() > 100000, "the content was read")
	quit(t.finish())
