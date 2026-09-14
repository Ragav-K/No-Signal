// PURE DART. No Flutter imports.

/// The question bank for Bluff Trivia.
///
/// The whole game rides on these being genuinely obscure — questions the
/// table has no real shot at knowing, so everyone is bluffing on equal
/// footing. If half the room already knows the answer, nobody bothers writing
/// a convincing fake and the round is dead on arrival.
///
/// House rules, same voice as [prompts.dart]:
///
///  * **Short answers.** A word, a name, a number, a short phrase. Anything
///    longer and a fake can't plausibly be mistaken for it — the whole game
///    depends on the real answer sitting on the ballot looking exactly as
///    made-up as everyone else's.
///  * **Surprising, not academic.** The fun is the "wait, WHAT" reaction when
///    the real answer is revealed, not testing what anyone studied.
///  * **PG.** Nothing that needs a content warning read out at a party.
library;

class BluffTriviaQuestion {
  final String question;

  /// The true answer. Kept short and specific on purpose — see the file
  /// doc comment.
  final String answer;

  const BluffTriviaQuestion({required this.question, required this.answer});
}

const kBluffTriviaQuestions = <BluffTriviaQuestion>[
  BluffTriviaQuestion(
    question: 'What was the first product ever sold with a barcode?',
    answer: 'Chewing gum',
  ),
  BluffTriviaQuestion(
    question: 'What do you call a group of flamingos?',
    answer: 'A flamboyance',
  ),
  BluffTriviaQuestion(
    question: 'What was Napoleon\'s cause of death, according to some historians?',
    answer: 'Stomach cancer',
  ),
  BluffTriviaQuestion(
    question: 'What everyday object did the inventor of the Pringles can ask to be buried in?',
    answer: 'A Pringles can',
  ),
  BluffTriviaQuestion(
    question: 'How many hearts does an octopus have?',
    answer: 'Three',
  ),
  BluffTriviaQuestion(
    question: 'What is the only food that never spoils?',
    answer: 'Honey',
  ),
  BluffTriviaQuestion(
    question: 'What was the world\'s first webcam originally pointed at?',
    answer: 'A coffee pot',
  ),
  BluffTriviaQuestion(
    question: 'What colour is a giraffe\'s tongue?',
    answer: 'Blue-black',
  ),
  BluffTriviaQuestion(
    question: 'What sport was originally played with a soccer ball and peach baskets?',
    answer: 'Basketball',
  ),
  BluffTriviaQuestion(
    question: 'What is the national animal of Scotland?',
    answer: 'The unicorn',
  ),
  BluffTriviaQuestion(
    question: 'How many bones does a shark have in its entire body?',
    answer: 'Zero',
  ),
  BluffTriviaQuestion(
    question: 'What was the original name of the search engine that became Google?',
    answer: 'BackRub',
  ),
  BluffTriviaQuestion(
    question: 'Which country invented the umbrella, over 3,000 years ago?',
    answer: 'China',
  ),
  BluffTriviaQuestion(
    question: 'What is a baby puffin called?',
    answer: 'A puffling',
  ),
  BluffTriviaQuestion(
    question: 'What was the first item ever sold on eBay?',
    answer: 'A broken laser pointer',
  ),
  BluffTriviaQuestion(
    question: 'How many times can the average person blink in a minute during a normal conversation?',
    answer: 'About twenty',
  ),
  BluffTriviaQuestion(
    question: 'What was the most popular boy\'s name in Tamil Nadu in the 1980s that has almost vanished today?',
    answer: 'Muthu',
  ),
  BluffTriviaQuestion(
    question: 'Which everyday fruit is technically classified as a berry, but a strawberry is not?',
    answer: 'The banana',
  ),
  BluffTriviaQuestion(
    question: 'What did the Wright brothers sell before they built airplanes?',
    answer: 'Bicycles',
  ),
  BluffTriviaQuestion(
    question: 'What is the loudest animal on Earth, relative to its size?',
    answer: 'The pistol shrimp',
  ),
  BluffTriviaQuestion(
    question: 'What common classroom item was originally invented to clean wallpaper?',
    answer: 'The eraser',
  ),
  BluffTriviaQuestion(
    question: 'How long can a cockroach survive without its head?',
    answer: 'About a week',
  ),
  BluffTriviaQuestion(
    question: 'What was the first CD ever manufactured, chosen to set the disc\'s playing time?',
    answer: 'Beethoven\'s Ninth Symphony',
  ),
  BluffTriviaQuestion(
    question: 'Which country gifted the Statue of Liberty to the United States?',
    answer: 'France',
  ),
  BluffTriviaQuestion(
    question: 'What is the only letter that does not appear in any Indian state name?',
    answer: 'Q',
  ),
  BluffTriviaQuestion(
    question: 'What is a group of crows called?',
    answer: 'A murder',
  ),
  BluffTriviaQuestion(
    question: 'What did the inventor of the Frisbee originally call it, after a pie company?',
    answer: 'The Frisbie',
  ),
  BluffTriviaQuestion(
    question: 'How many hours a day does a koala sleep, on average?',
    answer: 'About twenty',
  ),
  BluffTriviaQuestion(
    question: 'What was the first vegetable grown in space?',
    answer: 'Lettuce',
  ),
  BluffTriviaQuestion(
    question: 'What is the tallest mountain in the solar system, and it isn\'t on Earth?',
    answer: 'Olympus Mons',
  ),
  BluffTriviaQuestion(
    question: 'What everyday snack was invented by a St. Louis doctor as a protein substitute for patients?',
    answer: 'Peanut butter',
  ),
  BluffTriviaQuestion(
    question: 'What percentage of a cloud is actually water?',
    answer: 'About one percent',
  ),
  BluffTriviaQuestion(
    question: 'What was the first message ever sent by text (SMS)?',
    answer: '"Merry Christmas"',
  ),
  BluffTriviaQuestion(
    question: 'Which Indian city was originally called Madraspatnam?',
    answer: 'Chennai',
  ),
  BluffTriviaQuestion(
    question: 'What animal can sleep for up to three years at a time?',
    answer: 'The snail',
  ),
  BluffTriviaQuestion(
    question: 'What was the banana\'s original wild ancestor full of, that farmed bananas no longer have?',
    answer: 'Hard seeds',
  ),
  BluffTriviaQuestion(
    question: 'How many words does the average person speak per day?',
    answer: 'About sixteen thousand',
  ),
  BluffTriviaQuestion(
    question: 'What is the world\'s oldest known joke, roughly 3,900 years old, about?',
    answer: 'Flatulence',
  ),
  BluffTriviaQuestion(
    question: 'What did the "@" symbol represent before it became part of email addresses?',
    answer: 'A unit of accounting (price per unit)',
  ),
  BluffTriviaQuestion(
    question: 'What is the most stolen food in the world, according to the Guinness World Records?',
    answer: 'Cheese',
  ),
];
