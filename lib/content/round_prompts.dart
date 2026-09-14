// PURE DART. No Flutter imports.

/// Content for the three timed party games.
library;

/// Scattergories prompts. Everyone writes an answer starting with the letter.
///
/// Each one has to work for *any* letter the game can deal, which rules out
/// narrow ideas. Written for a Tamil Nadu group in plain English.
const kScattergoriesCategories = <String>[
  'A city in Tamil Nadu',
  'A city anywhere',
  'Something in a kitchen',
  'An animal',
  'A Tamil film',
  'A film of any language',
  'A boy name',
  'A girl name',
  'Something you wear',
  'A food',
  'A drink',
  'Something in a classroom',
  'A job',
  'Something cold',
  'A sport or game',
  'Something in a bathroom',
  'A colour, or something of that colour',
  'Something that smells',
  'A word people shout',
  'Something in your bag',
  'A TV show',
  'Something round',
  'A reason for being late',
  'Something you see on the road',
  'A body part',
  'Something noisy',
  'A school subject',
  'Something in a hospital',
  'Something on your phone',
  'A musical instrument',
  'Something you take on a trip',
  'Something sticky',
  'Something in a bus',
  'A gift',
  'Something you can throw',
  'A place people stand in a queue',
  'Something in a hostel room',
  'Something that breaks easily',
  'Something at a wedding',
  'A festival',
];

/// Letters the round can deal.
///
/// Q, X, Z, Y and U are left out. A round where nobody can answer anything is
/// not a hard round, it is a wasted two minutes.
const kScattergoriesLetters = <String>[
  'A',
  'B',
  'C',
  'D',
  'E',
  'F',
  'G',
  'H',
  'I',
  'J',
  'K',
  'L',
  'M',
  'N',
  'O',
  'P',
  'R',
  'S',
  'T',
  'W',
];

/// Categories for Bomb pass. Name one and pass it on, fast.
///
/// Deliberately shallow. Deep categories make people think, and thinking is
/// the opposite of what a ticking bomb wants — you should be able to blurt six
/// of these without pausing.
const kBombCategories = <String>[
  'Fruits',
  'Animals with four legs',
  'Things in a fridge',
  'Cricket players',
  'Tamil actors',
  'Tamil films',
  'Things that fly',
  'Cities in Tamil Nadu',
  'Things in this room',
  'Colours',
  'School subjects',
  'Things you sit on',
  'Ice cream flavours',
  'Things in a hospital',
  'Things that are red',
  'Musical instruments',
  'Types of footwear',
  'Things in a school bag',
  'Tiffin items',
  'Things you take to the beach',
  'Vegetables',
  'Things with wheels',
  'Things that melt',
  'Snacks',
  'Wild animals',
  'Things on a study table',
  'Ways to travel',
  'Sweets',
  'Things in a temple',
  'Things you find in a bus',
];

/// A Wavelength spectrum: two ends with a hidden target somewhere between.
class Spectrum {
  final String left;
  final String right;

  const Spectrum(this.left, this.right);

  @override
  String toString() => '$left ←→ $right';
}

/// Spectrums for Wavelength.
///
/// The good ones are **arguable at every point on the line**. "Dead ←→ Alive"
/// is useless because there is no middle. "Overrated ←→ Underrated" is
/// excellent because every position is defensible and the table will fight
/// about it — and that argument is the game.
const kSpectrums = <Spectrum>[
  Spectrum('Cold', 'Hot'),
  Spectrum('Overrated', 'Underrated'),
  Spectrum('Cheap', 'Costly'),
  Spectrum('Useless', 'Very useful'),
  Spectrum('Quiet', 'Loud'),
  Spectrum('Boring', 'Exciting'),
  Spectrum('Unhealthy', 'Healthy'),
  Spectrum('Easy to forget', 'Unforgettable'),
  Spectrum('Casual', 'Formal'),
  Spectrum('Easy', 'Hard'),
  Spectrum('Villain', 'Hero'),
  Spectrum('Guilty pleasure', 'Actually good'),
  Spectrum('Strange', 'Normal'),
  Spectrum('Waste of time', 'Time well spent'),
  Spectrum('Bad habit', 'Good habit'),
  Spectrum('Rude', 'Polite'),
  Spectrum('Temporary', 'Permanent'),
  Spectrum('Childish', 'Grown up'),
  Spectrum('Not worth the money', 'Worth every rupee'),
  Spectrum('Terrible advice', 'Great advice'),
  Spectrum('Hard to explain', 'Easy to explain'),
  Spectrum('Common', 'Rare'),
  Spectrum('Scary', 'Comforting'),
  Spectrum('A chore', 'A treat'),
  Spectrum('Mess food', 'Home food'),
  Spectrum('City', 'Village'),
  Spectrum('Old film', 'New film'),
  Spectrum('Rainy day', 'Sunny day'),
];
