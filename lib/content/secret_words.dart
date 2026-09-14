// PURE DART. No Flutter imports.

/// One guessable thing.
///
/// Shared by Who Am I?, 20 Questions, Charades and Pictionary.
class SecretWord {
  final String text;
  final String categoryId;
  final Difficulty difficulty;

  const SecretWord({
    required this.text,
    required this.categoryId,
    required this.difficulty,
  });

  @override
  String toString() => '$text ($categoryId/${difficulty.name})';
}

enum Difficulty { easy, medium, hard }

/// The bank, grouped by category and difficulty.
///
/// ## Written for Tamil Nadu, in plain English
///
/// Two rules, and they pull in opposite directions often enough to be worth
/// stating:
///
///  1. **Plain English words.** No `Sommelier`, no `Lexicographer`, no
///     `Kaleidoscope`. If a word needs a dictionary it kills the round while
///     somebody explains it.
///  2. **Local things.** Tamil names stay in Tamil where there is no honest
///     English word for them — *Idli*, *Pongal*, *Kolam*, *Meenakshi Temple*,
///     *Rajinikanth*. Translating those would be worse English, not simpler.
///
/// So: English grammar and English common nouns, Tamil proper nouns. Roughly
/// seven in ten entries are Tamil Nadu; the rest are things any Indian group
/// will know, so a friend visiting from out of state can still play.
///
/// Difficulty means **how hard to narrow down with yes/no questions**, not how
/// obscure the word is. `Cow` is easy because two questions rule out almost
/// everything. `Salt pan` is hard because it is narrow, not because it is a
/// difficult word.
const _bank = <String, Map<Difficulty, List<String>>>{
  'animal': {
    Difficulty.easy: [
      'Cow',
      'Dog',
      'Cat',
      'Crow',
      'Elephant',
      'Monkey',
      'Snake',
      'Goat',
      'Hen',
      'Rat',
      'Fish',
      'Frog',
      'Ant',
      'Lion',
      'Tiger',
      'Horse',
      'Rabbit',
      'Duck',
      'Pig',
      'Sheep',
    ],
    Difficulty.medium: [
      'Buffalo',
      'Peacock',
      'Squirrel',
      'Lizard',
      'Mosquito',
      'Cockroach',
      'Parrot',
      'Donkey',
      'Camel',
      'Bat',
      'Owl',
      'Eagle',
      'Crab',
      'Prawn',
      'Butterfly',
      'Spider',
      'Pigeon',
      'Street dog',
      'Bull',
      'Deer',
    ],
    Difficulty.hard: [
      'Temple elephant',
      'Mongoose',
      'Kingfisher',
      'Scorpion',
      'Snail',
      'Chameleon',
      'Starfish',
      'Jellyfish',
      'Earthworm',
      'Housefly',
      'Millipede',
      'Tortoise',
      'Wild boar',
      'Bandicoot',
      'Sparrow',
    ],
  },

  // People and characters — *not* jobs. Those live under 'job', and keeping
  // the two apart stops the same word turning up in two categories.
  'person': {
    Difficulty.easy: [
      'Baby',
      'Mother',
      'Father',
      'Grandfather',
      'Grandmother',
      'Best friend',
      'Neighbour',
      'Twin',
      'Bride',
      'Groom',
      'Ghost',
      'Superhero',
      'King',
      'Queen',
      'Robot',
      'Alien',
      'Clown',
      'Class topper',
      'Hostel roommate',
      'Village head',
    ],
    Difficulty.medium: [
      'Landlord',
      'Tourist',
      'Bodyguard',
      'Class monitor',
      'Teenager',
      'Toddler',
      'Newlywed',
      'Wedding guest',
      'Bus friend',
      'Tuition classmate',
      'Sleepwalker',
      'Time traveller',
      'Mascot',
      'Fortune teller',
      'Vampire',
      'Cricket fan',
      'Hostel senior',
      'School bully',
      'Pen friend',
      'Twin brother',
    ],
    Difficulty.hard: [
      'Back bencher',
      'Front bencher',
      'Gate crasher',
      'Late comer',
      'Morning walker',
      'Serial watcher',
      'Exam repeater',
      'Day scholar',
      'Lost child',
      'Queue jumper',
      'Loud neighbour',
      'Nosy relative',
      'Family friend',
      'Eye witness',
      'Stunt double',
    ],
  },

  'place': {
    Difficulty.easy: [
      'Beach',
      'School',
      'Kitchen',
      'Hospital',
      'Park',
      'Market',
      'Bathroom',
      'Bedroom',
      'Temple',
      'Bus stop',
      'Shop',
      'Farm',
      'Zoo',
      'Classroom',
      'Playground',
      'Cinema',
      'Bank',
      'Library',
      'Garden',
      'Railway station',
    ],
    Difficulty.medium: [
      'Marina Beach',
      'Chennai Central',
      'Meenakshi Temple',
      'Ooty',
      'Kodaikanal',
      'Rameswaram',
      'Tea shop',
      'Hostel mess',
      'Ration shop',
      'Petrol bunk',
      'Barber shop',
      'Fish market',
      'Bus stand',
      'Wedding hall',
      'Gym',
      'Museum',
      'Stadium',
      'Lodge',
      'Terrace',
      'Mahabalipuram',
    ],
    Difficulty.hard: [
      'Lighthouse',
      'Salt pan',
      'Tea estate',
      'Rice mill',
      'Cyclone shelter',
      'Boat jetty',
      'Water tank',
      'Panchayat office',
      'Cattle market',
      'Silk shop',
      'Sugarcane field',
      'Village pond',
      'Godown',
      'Toll gate',
      'Quarry',
    ],
  },

  'object': {
    Difficulty.easy: [
      'Spoon',
      'Umbrella',
      'Chair',
      'Pillow',
      'Clock',
      'Mirror',
      'Bottle',
      'Shoe',
      'Key',
      'Book',
      'Lamp',
      'Comb',
      'Towel',
      'Bucket',
      'Ladder',
      'Broom',
      'Candle',
      'Balloon',
      'Cricket bat',
      'Slippers',
    ],
    Difficulty.medium: [
      'Pressure cooker',
      'Mixie',
      'Ceiling fan',
      'Mosquito coil',
      'Steel plate',
      'Banana leaf',
      'Water can',
      'Tiffin box',
      'Iron box',
      'Torch',
      'Suitcase',
      'Helmet',
      'Whistle',
      'Scissors',
      'Rope',
      'Camera',
      'Calculator',
      'Hammer',
      'Match box',
      'Milk packet',
    ],
    Difficulty.hard: [
      'Kolam powder',
      'Coconut scraper',
      'Ration card',
      'Bus pass',
      'Cycle pump',
      'Rubber stamp',
      'Nail cutter',
      'Grinding stone',
      'Well pulley',
      'Sewing machine',
      'Fire extinguisher',
      'Weighing scale',
      'Oil lamp',
      'Cotton wick',
      'Betel leaf',
    ],
  },

  'movie': {
    Difficulty.easy: [
      'Baahubali',
      'Enthiran',
      'Sivaji',
      'Muthu',
      'Jailer',
      'Leo',
      'Beast',
      'Master',
      'Bigil',
      'Petta',
      'Kabali',
      'Theri',
      'Singam',
      'Vikram',
      'Ponniyin Selvan',
      'Thuppakki',
      'Mersal',
      'Sarkar',
      'Kaththi',
      'Vedalam',
    ],
    Difficulty.medium: [
      'Kaithi',
      'Asuran',
      '96',
      'Soorarai Pottru',
      'Jai Bhim',
      'Vada Chennai',
      'Pariyerum Perumal',
      'Super Deluxe',
      'Sarpatta Parambarai',
      'Visaranai',
      'Pizza',
      'Mankatha',
      'Anbe Sivam',
      'Nayakan',
      'Thalapathi',
      'Kaaka Muttai',
      'Aruvi',
      'Ratsasan',
      'Maanagaram',
      'Vikram Vedha',
    ],
    Difficulty.hard: [
      'Aaranya Kaandam',
      'Subramaniapuram',
      'Paruthiveeran',
      'Pithamagan',
      'Virumaandi',
      'Kanchivaram',
      'Aayirathil Oruvan',
      'Mouna Ragam',
      'Nizhalgal',
      'Sindhu Bhairavi',
      'Thevar Magan',
      'Iruvar',
      'Kuruthipunal',
      'Uthiripookkal',
      'Aandavan Kattalai',
    ],
  },

  'job': {
    Difficulty.easy: [
      'Teacher',
      'Doctor',
      'Farmer',
      'Police',
      'Cook',
      'Nurse',
      'Postman',
      'Barber',
      'Tailor',
      'Carpenter',
      'Fisherman',
      'Gardener',
      'Painter',
      'Singer',
      'Dancer',
      'Cleaner',
      'Watchman',
      'Shopkeeper',
      'Bus driver',
      'Driver',
    ],
    Difficulty.medium: [
      'Auto driver',
      'Bus conductor',
      'Tea shop owner',
      'Milk man',
      'Priest',
      'Electrician',
      'Plumber',
      'Mechanic',
      'Photographer',
      'Journalist',
      'Lawyer',
      'Engineer',
      'Accountant',
      'Dentist',
      'Pharmacist',
      'Lorry driver',
      'Flower seller',
      'Coconut seller',
      'Cable operator',
      'Bank clerk',
    ],
    Difficulty.hard: [
      'Silk weaver',
      'Salt worker',
      'Snake catcher',
      'Bee keeper',
      'Blacksmith',
      'Cobbler',
      'Potter',
      'Goldsmith',
      'Rice mill worker',
      'Toll booth worker',
      'Water tanker driver',
      'Court clerk',
      'Village accountant',
      'Lighthouse keeper',
      'Temple drummer',
    ],
  },

  // Added when the bank was localised: Tamil Nadu food is the single richest
  // source of guessable things, and half of it has no English name worth
  // using. 'Idli' stays 'Idli'.
  'food': {
    Difficulty.easy: [
      'Idli',
      'Dosa',
      'Rice',
      'Sambar',
      'Rasam',
      'Curd',
      'Coffee',
      'Tea',
      'Milk',
      'Banana',
      'Mango',
      'Coconut',
      'Egg',
      'Chicken',
      'Fish curry',
      'Vada',
      'Biryani',
      'Ice cream',
      'Chocolate',
      'Sugar',
    ],
    Difficulty.medium: [
      'Filter coffee',
      'Pongal',
      'Upma',
      'Parotta',
      'Chapati',
      'Payasam',
      'Murukku',
      'Mixture',
      'Bonda',
      'Uthappam',
      'Lemon rice',
      'Tamarind rice',
      'Curd rice',
      'Chicken 65',
      'Mutton curry',
      'Appalam',
      'Pickle',
      'Jaggery',
      'Butter milk',
      'Sweet box',
    ],
    Difficulty.hard: [
      'Idiyappam',
      'Appam',
      'Kesari',
      'Halwa',
      'Adhirasam',
      'Kozhukattai',
      'Puttu',
      'Kothu parotta',
      'Kuzhambu',
      'Poriyal',
      'Aviyal',
      'Medhu vada',
      'Masal vada',
      'Sundal',
      'Panagam',
    ],
  },

  /// Cinema people: actors, actresses, directors, music directors.
  ///
  /// Tamil first and heavily so — this is the category that makes the pack
  /// feel like it was written here rather than translated. Difficulty is how
  /// hard the name is to *narrow down*, not how good they are: everybody in
  /// the room knows Rajinikanth in one question, whereas Balu Mahendra takes a
  /// while even from people who love his films.
  ///
  /// Names are spelled the way a poster spells them.
  'cinema': {
    Difficulty.easy: [
      'Rajinikanth',
      'Kamal Haasan',
      'Vijay',
      'Ajith Kumar',
      'Suriya',
      'Chiyaan Vikram',
      'Dhanush',
      'Sivakarthikeyan',
      'Vijay Sethupathi',
      'Nayanthara',
      'Trisha',
      'Samantha',
      'Simbu',
      'Karthi',
      'Yogi Babu',
      'Vadivelu',
      'Santhanam',
      'A. R. Rahman',
      'Anirudh',
      'Shah Rukh Khan',
    ],
    Difficulty.medium: [
      'Sivaji Ganesan',
      'M. G. Ramachandran',
      'Prabhu',
      'Sathyaraj',
      'Prakash Raj',
      'Jyothika',
      'Keerthy Suresh',
      'Nassar',
      'Radikaa',
      'Khushbu',
      'Meena',
      'Mani Ratnam',
      'Shankar',
      'Ilaiyaraaja',
      'Aishwarya Rajesh',
      'Soori',
      'Arya',
      'Jayam Ravi',
      'Bharathiraja',
      'Amitabh Bachchan',
    ],
    Difficulty.hard: [
      'Gemini Ganesan',
      'Savitri',
      'K. Balachander',
      'Balu Mahendra',
      'Nagesh',
      'Manorama',
      'S. P. Balasubrahmanyam',
      'Vetrimaaran',
      'Lokesh Kanagaraj',
      'Pa. Ranjith',
      'Sarath Kumar',
      'Parthiban',
      'Revathi',
      'Sivakumar',
      'Sridevi',
    ],
  },

  /// Sport, which in this country mostly means cricket.
  ///
  /// The easy tier is whoever is on a hoarding this season plus the names
  /// everybody's father talks about. Tamil Nadu players are here in numbers —
  /// Ashwin, Washington Sundar, Dinesh Karthik — and so is Chennai's own
  /// Viswanathan Anand, who is not a cricketer at all.
  ///
  /// A warning for whoever edits this next: the easy tier goes stale. Half of
  /// it is current players, and current is a moving target.
  'sport': {
    Difficulty.easy: [
      'M. S. Dhoni',
      'Virat Kohli',
      'Rohit Sharma',
      'Sachin Tendulkar',
      'Jasprit Bumrah',
      'Ravindra Jadeja',
      'Hardik Pandya',
      'R. Ashwin',
      'Suryakumar Yadav',
      'Rishabh Pant',
      'Shubman Gill',
      'K. L. Rahul',
      'Kapil Dev',
      'Sourav Ganguly',
      'Rahul Dravid',
      'Yuvraj Singh',
      'P. V. Sindhu',
      'Neeraj Chopra',
      'Viswanathan Anand',
      'Sania Mirza',
    ],
    Difficulty.medium: [
      'Sunil Gavaskar',
      'Mohammed Shami',
      'Kuldeep Yadav',
      'Axar Patel',
      'Shreyas Iyer',
      'Yashasvi Jaiswal',
      'Mohammed Siraj',
      'Washington Sundar',
      'Dinesh Karthik',
      'Murali Vijay',
      'Sanju Samson',
      'Harmanpreet Kaur',
      'Smriti Mandhana',
      'Mithali Raj',
      'Jhulan Goswami',
      'Anil Kumble',
      'Harbhajan Singh',
      'Zaheer Khan',
      'Virender Sehwag',
      'V. V. S. Laxman',
    ],
    Difficulty.hard: [
      'Krishnamachari Srikkanth',
      'Sadagoppan Ramesh',
      'Laxman Sivaramakrishnan',
      'Sharath Kamal',
      'Sathiyan Gnanasekaran',
      'Vijay Amritraj',
      'Leander Paes',
      'Mahesh Bhupathi',
      'Pullela Gopichand',
      'Saina Nehwal',
      'Mary Kom',
      'Abhinav Bindra',
      'Dipa Karmakar',
      'Milkha Singh',
      'P. T. Usha',
    ],
  },

  /// Leaders: the freedom movement, the presidents, the chief ministers.
  ///
  /// Weighted towards figures everybody already agrees are famous — Gandhi,
  /// Kalam, Kamaraj, Periyar — rather than towards whoever is arguing on the
  /// news this week. There are living politicians here because they are
  /// household names and the game is guessing, not endorsing, but the list
  /// deliberately does not stack itself with them: this is meant to be played
  /// by friends in one room, and a category that starts a real argument is a
  /// category nobody picks twice.
  'leader': {
    Difficulty.easy: [
      'Mahatma Gandhi',
      'Jawaharlal Nehru',
      'A. P. J. Abdul Kalam',
      'B. R. Ambedkar',
      'Sardar Patel',
      'Subhas Chandra Bose',
      'Indira Gandhi',
      'Narendra Modi',
      'M. K. Stalin',
      'Jayalalithaa',
      'M. Karunanidhi',
      'K. Kamaraj',
      'Periyar',
      'Bhagat Singh',
      'Rani Lakshmibai',
      'Chhatrapati Shivaji',
      'Ashoka',
      'Akbar',
      'Sarojini Naidu',
      'Droupadi Murmu',
    ],
    Difficulty.medium: [
      'Rajiv Gandhi',
      'Lal Bahadur Shastri',
      'C. N. Annadurai',
      'C. Rajagopalachari',
      'V. O. Chidambaram Pillai',
      'Subramania Bharati',
      'Veerapandiya Kattabomman',
      'Atal Bihari Vajpayee',
      'Manmohan Singh',
      'Sonia Gandhi',
      'Rahul Gandhi',
      'Amit Shah',
      'Edappadi Palaniswami',
      'Vijayakanth',
      'Sarvepalli Radhakrishnan',
      'Rajendra Prasad',
      'Morarji Desai',
      'Jyoti Basu',
      'Mamata Banerjee',
      'Yogi Adityanath',
    ],
    Difficulty.hard: [
      'Maruthu Pandiyar',
      'Velu Nachiyar',
      'Muthuramalinga Thevar',
      'Tiruppur Kumaran',
      'Subramanya Siva',
      'Anna Hazare',
      'Vinoba Bhave',
      'Dadabhai Naoroji',
      'Bal Gangadhar Tilak',
      'Gopal Krishna Gokhale',
      'Lala Lajpat Rai',
      'Maulana Azad',
      'Chandra Shekhar Azad',
      'Birsa Munda',
      'Raja Ram Mohan Roy',
    ],
  },
};

/// The flattened bank — 385 entries across seven categories and three levels.
final List<SecretWord> kSecretWords = [
  for (final category in _bank.entries)
    for (final tier in category.value.entries)
      for (final text in tier.value)
        SecretWord(text: text, categoryId: category.key, difficulty: tier.key),
];

/// The category ids the bank covers.
final List<String> kWordCategories = _bank.keys.toList();

/// Words matching a category and difficulty.
///
/// Falls back rather than returning empty — a round must always be dealable.
/// Difficulty is relaxed before the category, because the category is what the
/// group actually chose.
List<SecretWord> secretWordsFor({String? categoryId, Difficulty? difficulty}) {
  final wantsCategory = categoryId != null && categoryId != 'any';

  var pool = kSecretWords.where((w) {
    final categoryOk = !wantsCategory || w.categoryId == categoryId;
    final difficultyOk = difficulty == null || w.difficulty == difficulty;
    return categoryOk && difficultyOk;
  }).toList();

  if (pool.isEmpty && wantsCategory) {
    pool = kSecretWords.where((w) => w.categoryId == categoryId).toList();
  }

  return pool.isEmpty ? kSecretWords : pool;
}
