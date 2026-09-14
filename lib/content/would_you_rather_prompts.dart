// PURE DART. No Flutter imports.

/// Prompt deck for Would You Rather.
///
/// Same house rules as `lib/content/prompts.dart` — this deck exists to be
/// read out loud to the whole group, so it follows the identical voice:
///
///  * **Plain English, short sentences.** Nothing that needs re-reading.
///  * **Things that actually happen here** — hostel, mess food, bus passes,
///    exams, cousins at weddings, the family WhatsApp group.
///  * **No alcohol, no money, nobody leaves the room.**
///  * **Spicy is fine, damaging is not.** Nothing about family problems,
///    marks, money or anyone's body.
library;

/// One prompt: a forced choice between [optionA] and [optionB].
///
/// A plain record rather than a class — there is no behaviour here, just two
/// strings, and a record keeps the deck below readable as a flat literal
/// list instead of a wall of `WouldYouRatherPrompt(...)` constructor calls.
typedef WouldYouRatherPrompt = ({String optionA, String optionB});

const kWouldYouRather = <WouldYouRatherPrompt>[
  (
    optionA: 'Fail one exam every semester',
    optionB: 'Never get a hall ticket on time',
  ),
  (
    optionA: 'Eat mess food for every meal, forever',
    optionB: 'Never eat outside food again',
  ),
  (
    optionA: 'Have your search history read out loud',
    optionB: 'Have your gallery scrolled through by your parents',
  ),
  (
    optionA: 'Always be five minutes late',
    optionB: 'Always be an hour early',
  ),
  (
    optionA: 'Lose your charger every single week',
    optionB: 'Lose your bus pass every single week',
  ),
  (
    optionA: 'Get roasted by your friends in public',
    optionB: 'Get roasted by relatives at a wedding',
  ),
  (
    optionA: 'Attend every 8 AM class',
    optionB: 'Never sleep before 2 AM again',
  ),
  (
    optionA: 'Have wifi that disconnects every ten minutes',
    optionB: 'Have a phone stuck at 1% battery all day',
  ),
  (
    optionA: 'Be the topic of the class WhatsApp group for a day',
    optionB: 'Be the topic of the family WhatsApp group for a day',
  ),
  (
    optionA: 'Get caught copying in an exam',
    optionB: 'Get caught bunking by a professor who knows your parents',
  ),
  (
    optionA: 'Only travel by crowded bus for a year',
    optionB: 'Only travel by cycle for a year, rain or shine',
  ),
  (
    optionA: 'Have a group project with someone who never replies',
    optionB: 'Have a group project with someone who does everything wrong',
  ),
  (
    optionA: 'Never get network in your hostel room',
    optionB: 'Never get hot water in your hostel bathroom',
  ),
  (
    optionA: 'Forget your ID on exam day',
    optionB: 'Forget your assignment on submission day',
  ),
  (
    optionA: 'Have every embarrassing childhood photo public',
    optionB: 'Have every awkward voice note public',
  ),
  (
    optionA: 'Be forced to sing at every family function',
    optionB: 'Be forced to dance at every family function',
  ),
  (
    optionA: 'Get a haircut you hate right before college photos',
    optionB: 'Wear the same outfit twice in the same week, everyone notices',
  ),
  (
    optionA: 'Always lose at cards in front of everyone',
    optionB: 'Always be picked last for a team',
  ),
  (
    optionA: 'Have your professor read your chat with a friend',
    optionB: 'Have your friend read your chat with your professor',
  ),
  (
    optionA: 'Never get invited to the good hostel gossip',
    optionB: 'Always be the one gossip is about',
  ),
  (
    optionA: 'Live with a roommate who talks in their sleep',
    optionB: 'Live with a roommate who never stops talking, ever',
  ),
  (
    optionA: 'Have every text autocorrect wrong for a week',
    optionB: 'Have every call go on speaker by accident',
  ),
  (
    optionA: 'Get stuck doing all the group presentation slides',
    optionB: 'Get stuck presenting slides you have never seen',
  ),
  (
    optionA: 'Miss the last bus home once a month',
    optionB: 'Miss breakfast in the mess every single day',
  ),
  (
    optionA: 'Have a relative ask about your marks at every gathering',
    optionB: 'Have a relative ask when you are getting married, at every gathering',
  ),
  (
    optionA: 'Only get internet at 2 AM',
    optionB: 'Only get internet during class hours',
  ),
  (
    optionA: 'Have your worst joke become a running joke for a year',
    optionB: 'Have your worst photo become a group DP for a year',
  ),
  (
    optionA: 'Get every answer right but run out of exam time',
    optionB: 'Finish early but blank on the last two answers',
  ),
  (
    optionA: 'Be stuck in a lift with your strictest professor',
    optionB: 'Be stuck in a lift with your ex',
  ),
  (
    optionA: 'Never be allowed to skip a family function again',
    optionB: 'Never be allowed to skip an 8 AM class again',
  ),
  (
    optionA: 'Have your phone screen crack a week before exams',
    optionB: 'Have your laptop die a week before a submission',
  ),
  (
    optionA: 'Always get the seat next to the fan that does not work',
    optionB: 'Always get the seat right in front of the teacher',
  ),
  (
    optionA: 'Be forced to speak only in English for a week',
    optionB: 'Be forced to speak only in your mother tongue for a week',
  ),
  (
    optionA: 'Have your crush read your notes app',
    optionB: 'Have your crush read your search history',
  ),
  (
    optionA: 'Redo your worst semester',
    optionB: 'Redo your worst family function',
  ),
  (
    optionA: 'Get a lecture from your parents on speaker in public',
    optionB: 'Get a lecture from a professor in front of the whole class',
  ),
  (
    optionA: 'Never get a window seat on a bus again',
    optionB: 'Never get the last piece of food at a mess table again',
  ),
  (
    optionA: 'Have every auto driver overcharge you, always',
    optionB: 'Have every canteen order come out wrong, always',
  ),
  (
    optionA: 'Study for finals with constant power cuts',
    optionB: 'Study for finals with a roommate who talks through it all',
  ),
  (
    optionA: 'Be known as the one who always cries at goodbyes',
    optionB: 'Be known as the one who is never on time to anything',
  ),
  (
    optionA: 'Get all your gossip texts screenshotted and shared',
    optionB: 'Get all your dramatic voice notes shared',
  ),
  (
    optionA: 'Have a strict warden who checks the hostel every night',
    optionB: 'Have a roommate who reports everything you do to the group',
  ),
  (
    optionA: 'Never win an argument with your family again',
    optionB: 'Never win an argument with your friends again',
  ),
  (
    optionA: 'Have to explain your bank statement to your parents',
    optionB: 'Have to explain your call history to your parents',
  ),
];
