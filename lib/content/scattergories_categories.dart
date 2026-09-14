// PURE DART. No Flutter imports.

/// Category prompts and the letter pool for Scattergories.
///
/// House rules, same voice as `prompts.dart`: plain English, short prompts,
/// a mix of universal categories anyone can answer and ones flavoured for a
/// college hostel crowd in Tamil Nadu (mess food, bus routes, WhatsApp
/// groups). Nothing that needs a dictionary — a category should be
/// answerable by everyone at the table inside the writing timer, or it's not
/// pulling its weight.
library;

const kScattergoriesCategories = <String>[
  'A boy\'s name',
  'A girl\'s name',
  'A fruit',
  'A vegetable',
  'A movie you have actually watched',
  'A colour',
  'An animal',
  'A city in India',
  'A country',
  'Something you find in a hostel room',
  'A snack from the mess',
  'A bus route or stop you know',
  'A subject you are tired of',
  'A WhatsApp group name',
  'A cricket player',
  'A South Indian dish',
  'Something that is always late',
  'A word for money, slang included',
  'A brand of chappal or shoes',
  'A reason to bunk class',
  'Something you would find in someone\'s bag',
  'A festival',
  'A river',
  'A superhero',
  'A word that describes your roommate',
  'Something sold outside college gates',
  'A song you know all the words to',
  'A thing parents always ask about',
  'A profession',
  'A thing you do at 2 a.m. instead of sleeping',
  'A app on your phone',
  'A thing that smells bad in a hostel',
  'A excuse for missing an assignment',
  'A thing found in a first-aid kit',
  'A word to describe canteen chai',
];

/// Letters the round draws from.
///
/// `Q`, `X` and `Z` are left out on purpose. They are not *impossible* — you
/// can strain out "Xylophone" or "Zebra" — but across a full board of ~5
/// categories in a house-rules timer, they reliably produce blanks rather
/// than answers, which is a dead round rather than a hard one. Everything
/// else stays in, including trickier letters like `U` and `V`, because
/// those are merely hard, not empty — and "hard" is exactly the tension the
/// game is supposed to create.
const kScattergoriesLetters = <String>[
  'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L', 'M',
  'N', 'O', 'P', 'R', 'S', 'T', 'U', 'V', 'W', 'Y',
];

/// How many categories are dealt per round.
const kScattergoriesCategoriesPerRound = 5;
