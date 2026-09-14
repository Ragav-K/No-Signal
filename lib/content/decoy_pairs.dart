// PURE DART. No Flutter imports.
import 'secret_words.dart' show Difficulty;

/// A real word and the decoy the imposter gets instead.
///
/// The pair is the whole design of Imposter. Give the imposter *Dosa* while
/// everyone else has *Idli* and they will confidently describe something flat
/// eaten with chutney — and the table has to work out whose clues are slightly
/// off.
class DecoyPair {
  final String real;
  final String decoy;
  final String categoryId;

  /// How **close** the two words are, which is the inverse of how hard the
  /// round is for the table.
  ///
  ///  * easy   — a clear gap (`Cow` / `Crow`). The imposter slips fast.
  ///  * medium — same family (`Idli` / `Dosa`).
  ///  * hard   — almost the same thing (`Idli` / `Idiyappam`). The imposter can
  ///    survive on vague clues all the way to the vote.
  final Difficulty difficulty;

  const DecoyPair({
    required this.real,
    required this.decoy,
    required this.categoryId,
    required this.difficulty,
  });

  @override
  String toString() => '$real/$decoy ($categoryId/${difficulty.name})';
}

/// Pairs as plain couples, grouped for editing.
///
/// Same house rules as the word bank: plain English, Tamil proper nouns where
/// there is no honest English word. Food is the richest source of good hard
/// pairs here, because Tamil Nadu has a dozen things that are all "steamed rice
/// batter" and everybody can tell them apart instantly.
const _pairs = <String, Map<Difficulty, List<List<String>>>>{
  'animal': {
    Difficulty.easy: [
      ['Cow', 'Crow'],
      ['Elephant', 'Monkey'],
      ['Fish', 'Bird'],
      ['Snake', 'Rabbit'],
      ['Lion', 'Goat'],
    ],
    Difficulty.medium: [
      ['Dog', 'Cat'],
      ['Cow', 'Buffalo'],
      ['Goat', 'Sheep'],
      ['Crow', 'Pigeon'],
      ['Tiger', 'Leopard'],
      ['Duck', 'Hen'],
      ['Rat', 'Squirrel'],
      ['Eagle', 'Owl'],
    ],
    Difficulty.hard: [
      ['Crocodile', 'Alligator'],
      ['Frog', 'Toad'],
      ['Turtle', 'Tortoise'],
      ['Prawn', 'Crab'],
      ['Mosquito', 'Housefly'],
      ['Lizard', 'Chameleon'],
    ],
  },

  'place': {
    Difficulty.easy: [
      ['Beach', 'Hill station'],
      ['Hospital', 'School'],
      ['Kitchen', 'Garden'],
      ['Temple', 'Market'],
      ['Zoo', 'Bank'],
    ],
    Difficulty.medium: [
      ['Marina Beach', 'Elliot Beach'],
      ['Ooty', 'Kodaikanal'],
      ['Tea shop', 'Hostel mess'],
      ['Bus stand', 'Railway station'],
      ['Cinema', 'Wedding hall'],
      ['Gym', 'Playground'],
      ['Temple', 'Church'],
      ['Ration shop', 'Petrol bunk'],
    ],
    Difficulty.hard: [
      ['Hospital', 'Clinic'],
      ['Lodge', 'Hotel'],
      ['Bus stand', 'Bus depot'],
      ['Pond', 'Lake'],
      ['Terrace', 'Balcony'],
      ['Godown', 'Store room'],
    ],
  },

  'object': {
    Difficulty.easy: [
      ['Umbrella', 'Cricket bat'],
      ['Bucket', 'Book'],
      ['Candle', 'Ladder'],
      ['Mirror', 'Shoe'],
      ['Broom', 'Bottle'],
    ],
    Difficulty.medium: [
      ['Mixie', 'Grinder'],
      ['Umbrella', 'Raincoat'],
      ['Candle', 'Oil lamp'],
      ['Steel plate', 'Banana leaf'],
      ['Tiffin box', 'Water can'],
      ['Torch', 'Table lamp'],
      ['Slippers', 'Shoes'],
      ['Mosquito coil', 'Mosquito net'],
    ],
    Difficulty.hard: [
      ['Spoon', 'Fork'],
      ['Pencil', 'Pen'],
      ['Tumbler', 'Glass'],
      ['Bench', 'Stool'],
      ['Rope', 'Thread'],
      ['Bag', 'Sack'],
    ],
  },

  'job': {
    Difficulty.easy: [
      ['Doctor', 'Farmer'],
      ['Police', 'Cook'],
      ['Teacher', 'Mechanic'],
      ['Singer', 'Plumber'],
      ['Barber', 'Fisherman'],
    ],
    Difficulty.medium: [
      ['Doctor', 'Nurse'],
      ['Auto driver', 'Bus driver'],
      ['Police', 'Watchman'],
      ['Farmer', 'Gardener'],
      ['Tailor', 'Weaver'],
      ['Cook', 'Waiter'],
      ['Painter', 'Carpenter'],
      ['Postman', 'Milk man'],
    ],
    Difficulty.hard: [
      ['Teacher', 'Lecturer'],
      ['Barber', 'Hair stylist'],
      ['Lawyer', 'Judge'],
      ['Doctor', 'Dentist'],
      ['Goldsmith', 'Blacksmith'],
      ['Bus driver', 'Lorry driver'],
    ],
  },

  'person': {
    Difficulty.easy: [
      ['Grandmother', 'Postman'],
      ['Baby', 'King'],
      ['Bride', 'Ghost'],
      ['Twin', 'Clown'],
      ['Neighbour', 'Alien'],
    ],
    Difficulty.medium: [
      ['Grandmother', 'Aunt'],
      ['Best friend', 'Hostel roommate'],
      ['Neighbour', 'Landlord'],
      ['Bride', 'Bridesmaid'],
      ['Class topper', 'Class monitor'],
      ['Tourist', 'Wedding guest'],
    ],
    Difficulty.hard: [
      ['Back bencher', 'Front bencher'],
      ['Toddler', 'Baby'],
      ['Guest', 'Visitor'],
      ['Day scholar', 'Hostel student'],
      ['Cousin', 'Nephew'],
    ],
  },

  'food': {
    Difficulty.easy: [
      ['Idli', 'Biryani'],
      ['Filter coffee', 'Ice cream'],
      ['Dosa', 'Rasam'],
      ['Vada', 'Payasam'],
      ['Curd rice', 'Chicken 65'],
    ],
    Difficulty.medium: [
      ['Idli', 'Dosa'],
      ['Sambar', 'Rasam'],
      ['Filter coffee', 'Tea'],
      ['Pongal', 'Upma'],
      ['Vada', 'Bonda'],
      ['Parotta', 'Chapati'],
      ['Payasam', 'Halwa'],
      ['Murukku', 'Mixture'],
    ],
    Difficulty.hard: [
      ['Idli', 'Idiyappam'],
      ['Uthappam', 'Dosa'],
      ['Medhu vada', 'Masal vada'],
      ['Sambar', 'Kuzhambu'],
      ['Appam', 'Idiyappam'],
      ['Kesari', 'Halwa'],
    ],
  },

  'movie': {
    Difficulty.easy: [
      ['Horror film', 'Comedy'],
      ['Cartoon', 'Documentary'],
      ['Action film', 'Love story'],
      ['Old film', 'New film'],
    ],
    Difficulty.medium: [
      ['Horror film', 'Thriller'],
      ['Hero', 'Villain'],
      ['Comedy scene', 'Fight scene'],
      ['Song scene', 'Dance scene'],
      ['Interval', 'Climax'],
    ],
    Difficulty.hard: [
      ['Trailer', 'Teaser'],
      ['Director', 'Producer'],
      ['Hero', 'Hero friend'],
      ['Part 1', 'Part 2'],
      ['Subtitle', 'Dubbing'],
    ],
  },

  /// Cinema pairs.
  ///
  /// The best category in the game for a hard round: two heroes of the same
  /// era described in vague terms are almost impossible to tell apart, and
  /// half the table will argue about the answer afterwards anyway.
  'cinema': {
    Difficulty.easy: [
      ['Rajinikanth', 'Nayanthara'],
      ['Vijay', 'Ilaiyaraaja'],
      ['Vadivelu', 'Mani Ratnam'],
      ['Trisha', 'Yogi Babu'],
      ['A. R. Rahman', 'Dhanush'],
    ],
    Difficulty.medium: [
      ['Vijay', 'Suriya'],
      ['Dhanush', 'Sivakarthikeyan'],
      ['Trisha', 'Samantha'],
      ['Vadivelu', 'Santhanam'],
      ['A. R. Rahman', 'Anirudh'],
      ['Mani Ratnam', 'Shankar'],
    ],
    Difficulty.hard: [
      ['Vijay', 'Ajith Kumar'],
      ['Rajinikanth', 'Kamal Haasan'],
      ['Chiyaan Vikram', 'Suriya'],
      ['Vetrimaaran', 'Lokesh Kanagaraj'],
      ['Sivaji Ganesan', 'Gemini Ganesan'],
    ],
  },

  /// Sport pairs.
  'sport': {
    Difficulty.easy: [
      ['M. S. Dhoni', 'P. V. Sindhu'],
      ['Virat Kohli', 'Viswanathan Anand'],
      ['Sachin Tendulkar', 'Neeraj Chopra'],
      ['Jasprit Bumrah', 'Sania Mirza'],
    ],
    Difficulty.medium: [
      ['Virat Kohli', 'Rohit Sharma'],
      ['M. S. Dhoni', 'Rishabh Pant'],
      ['Jasprit Bumrah', 'Mohammed Shami'],
      ['Sachin Tendulkar', 'Sunil Gavaskar'],
      ['Anil Kumble', 'Harbhajan Singh'],
    ],
    Difficulty.hard: [
      ['R. Ashwin', 'Ravindra Jadeja'],
      ['Rohit Sharma', 'Shubman Gill'],
      ['Smriti Mandhana', 'Harmanpreet Kaur'],
      ['Leander Paes', 'Mahesh Bhupathi'],
      ['Sharath Kamal', 'Sathiyan Gnanasekaran'],
    ],
  },

  /// Leader pairs.
  ///
  /// Kept to figures far enough apart in time that the round is about
  /// describing a person, not about whose side you are on.
  'leader': {
    Difficulty.easy: [
      ['Mahatma Gandhi', 'Rani Lakshmibai'],
      ['A. P. J. Abdul Kalam', 'Periyar'],
      ['Indira Gandhi', 'Ashoka'],
      ['Bhagat Singh', 'Akbar'],
    ],
    Difficulty.medium: [
      ['Jawaharlal Nehru', 'Lal Bahadur Shastri'],
      ['M. Karunanidhi', 'Jayalalithaa'],
      ['K. Kamaraj', 'C. N. Annadurai'],
      ['B. R. Ambedkar', 'Sarojini Naidu'],
      ['Subhas Chandra Bose', 'Bhagat Singh'],
    ],
    Difficulty.hard: [
      ['Mahatma Gandhi', 'Jawaharlal Nehru'],
      ['Bal Gangadhar Tilak', 'Gopal Krishna Gokhale'],
      ['Maruthu Pandiyar', 'Veerapandiya Kattabomman'],
      ['Rajendra Prasad', 'Sarvepalli Radhakrishnan'],
      ['Lala Lajpat Rai', 'Chandra Shekhar Azad'],
    ],
  },
};

/// The flattened pair bank.
final List<DecoyPair> kDecoyPairs = [
  for (final category in _pairs.entries)
    for (final tier in category.value.entries)
      for (final couple in tier.value)
        DecoyPair(
          real: couple[0],
          decoy: couple[1],
          categoryId: category.key,
          difficulty: tier.key,
        ),
];

/// Pairs matching a category and difficulty, never empty.
List<DecoyPair> decoyPairsFor({String? categoryId, Difficulty? difficulty}) {
  final wantsCategory = categoryId != null && categoryId != 'any';

  var pool = kDecoyPairs.where((p) {
    final categoryOk = !wantsCategory || p.categoryId == categoryId;
    final difficultyOk = difficulty == null || p.difficulty == difficulty;
    return categoryOk && difficultyOk;
  }).toList();

  if (pool.isEmpty && wantsCategory) {
    pool = kDecoyPairs.where((p) => p.categoryId == categoryId).toList();
  }

  return pool.isEmpty ? kDecoyPairs : pool;
}
