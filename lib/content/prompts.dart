// PURE DART. No Flutter imports.

/// Prompt decks for the content-driven games.
///
/// These games are almost entirely content — the mechanics are a turn counter
/// and a deck — so whether they are fun is decided here and nowhere else.
///
/// House rules, written for a college group in Tamil Nadu:
///
///  * **Plain English, short sentences.** Nothing that needs re-reading.
///  * **Things that actually happen here** — hostel, mess food, bus passes,
///    exams, cousins at weddings, the family WhatsApp group.
///  * **No alcohol, no money, nobody leaves the room.** Dares must be doable
///    sitting in a circle in under a minute.
///  * **Spicy is fine, damaging is not.** The person who gets burned stops
///    playing and the evening dies with them. Nothing about family problems,
///    marks, money or anyone's body.
library;

const kTruths = <String>[
  'What is the last thing you searched on your phone?',
  'Who in this room would you call first if you were in trouble?',
  'What is the biggest lie you have told a teacher?',
  'What is the worst excuse you have given for being late?',
  'Which app do you waste the most time on?',
  'What is something you pretend to understand but do not?',
  'Who did you have a crush on in school?',
  'What is the most childish thing you still do?',
  'What is the worst haircut you have had?',
  'What is your most useless talent?',
  'What is something you have never told your parents?',
  'Which of your habits annoys people the most?',
  'What is the longest you have gone without a bath?',
  'What is the worst food you have eaten in the mess?',
  'Who here would you swap lives with for one week?',
  'What is the last thing that made you cry?',
  'What is your biggest fear that makes no sense?',
  'Have you ever pretended to like a gift? Which one?',
  'What is the meanest thing you have said out loud?',
  'What is a rumour you believed about someone here?',
  'Which teacher did you dislike the most, and why?',
  'What is the silliest reason you have skipped class?',
  'What is something everyone loves that you cannot stand?',
  'When did you last lie to someone in this room?',
  'What would the title of your life story be?',
  'What is the most money you have wasted on something useless?',
  'Have you ever ignored a call from home on purpose?',
  'What is the worst advice you have given someone?',
  'Which film have you watched the most times?',
  'What is something you are secretly proud of?',
];

const kDares = <String>[
  'Speak only in a whisper until your next turn.',
  'Do an impression of someone in this room. They decide when to stop.',
  'Sing the last song you listened to.',
  'Talk in a different accent until your next turn.',
  'Let the group give you a new name for the rest of the game.',
  'Do twenty jumping jacks without stopping.',
  'Say the alphabet backwards with no help.',
  'Balance something on your head for two turns.',
  'Say one nice thing about every person here.',
  'Speak only in questions until your next turn.',
  'Act out your morning routine in thirty seconds.',
  'Be an animal the group chooses for one full minute.',
  'Tell a joke. If nobody laughs, tell another one.',
  'Hold a plank for as long as the group counts.',
  'Swap one thing you are wearing with the person on your right.',
  'Describe the nearest object like a film hero would.',
  'Do a slow motion celebration, standing up.',
  'Speak in rhyme until your next turn.',
  'Act like the person on your left until someone guesses who.',
  'Do your best evil laugh three times.',
  'Commentate on what everyone is doing for one minute.',
  'Look into someone eyes for thirty seconds without laughing.',
  'Answer three quick questions from the group with no thinking.',
  'Dance for ten seconds with no music.',
  'Text a friend "I made a big mistake" and nothing else.',
  'Read your last five messages out loud.',
  'Do a dramatic reading of the nearest packet or label.',
  'Let someone style your hair with their hands.',
  'Copy the next person who speaks, word for word, for one minute.',
  'Walk across the room like you are on a ramp.',
];

/// Statements for Never Have I Ever.
///
/// Written so that "I have" is the *interesting* answer. A statement almost
/// nobody has done produces silence, which kills the round — these aim for
/// about half the room putting a finger down.
const kNeverHaveIEver = <String>[
  'slept in class',
  'pretended to be on a call to avoid someone',
  'sent a message to the wrong person',
  'eaten food that fell on the floor',
  'lied about finishing an assignment',
  'forgotten someone name while talking to them',
  'stayed up all night before an exam',
  'sung loudly thinking nobody could hear',
  'blamed my brother or sister for something I did',
  'skipped class just to sleep',
  'cried during a film',
  'laughed at a joke I did not understand',
  'taken a photo of my food before eating',
  'called a teacher amma or appa by mistake',
  'copied an answer in an exam',
  'ignored a call from home on purpose',
  'read my own message again and felt embarrassed',
  'worn the same shirt three days in a row',
  'said "you too" when it made no sense',
  'left a group chat dramatically',
  'watched a whole series in one day',
  'pretended to know a song I had never heard',
  'lost something and blamed someone else',
  'eaten instant noodles four days in a row',
  'fallen down in public and acted normal',
  'looked at someone profile for far too long',
  'promised to return something and never did',
  'agreed to plans I never planned to attend',
  'missed a bus stop because I was on my phone',
  'pretended my phone had no charge to avoid replying',
];

/// Opening lines for Story chain.
///
/// Each has to survive being handed to someone who can see nothing but the
/// previous sentence, so they set a scene without demanding a plot.
const kStoryStarters = <String>[
  'The last bus had gone and the power was out.',
  'Nobody in the hostel could explain the noise from room 42.',
  'The parcel had no address, only a name nobody knew.',
  'It was the third morning the cat had been waiting at the gate.',
  'The question paper had only one question on it.',
  'She found a key taped under the canteen table.',
  'The power cut lasted eleven minutes, and after that nothing was the same.',
  'He agreed to the trip before asking where they were going.',
  'The wedding photographer had caught something in the background.',
  'On the last day of college the notice board was completely empty.',
  'The train stopped between two stations and stayed there.',
  'Everyone got the same message at the same moment.',
  'The tea shop owner refused to serve anyone that morning.',
  'A stray dog followed them from the bus stop and would not leave.',
];
