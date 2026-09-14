// PURE DART. No Flutter imports.

/// One Taboo card: a word to get your team to say, and the words you are not
/// allowed to say while describing it.
///
/// Kept intentionally simple — just two fields — because a card is exactly
/// that in real Taboo: no category, no difficulty. Anyone can draw any card.
class TabooCard {
  final String word;
  final List<String> tabooWords;

  const TabooCard({required this.word, required this.tabooWords});

  @override
  String toString() => '$word (${tabooWords.join(", ")})';
}

/// The deck. At least 40 cards, written for the same college group as
/// [kTruths] and [kDares] in `prompts.dart` — plain English, short, and
/// things that actually come up in hostel life, campus life and Tamil Nadu
/// pop culture. Nothing here needs a dictionary to describe or to guess.
const kTabooCards = <TabooCard>[
  TabooCard(
    word: 'Hostel',
    tabooWords: ['Room', 'Warden', 'Mess', 'Roommate', 'College'],
  ),
  TabooCard(
    word: 'Biryani',
    tabooWords: ['Rice', 'Chicken', 'Spicy', 'Food', 'Dindigul'],
  ),
  TabooCard(
    word: 'Auto rickshaw',
    tabooWords: ['Driver', 'Meter', 'Three wheels', 'Traffic', 'Fare'],
  ),
  TabooCard(
    word: 'WhatsApp',
    tabooWords: ['Message', 'Group', 'Blue tick', 'Phone', 'Chat'],
  ),
  TabooCard(
    word: 'Rajinikanth',
    tabooWords: ['Actor', 'Movie', 'Superstar', 'Tamil', 'Style'],
  ),
  TabooCard(
    word: 'Filter coffee',
    tabooWords: ['Tumbler', 'Davara', 'Hot', 'Morning', 'Degree'],
  ),
  TabooCard(
    word: 'Exam hall',
    tabooWords: ['Test', 'Seat', 'Invigilator', 'Paper', 'Marks'],
  ),
  TabooCard(
    word: 'Power cut',
    tabooWords: ['Electricity', 'Dark', 'Inverter', 'Current', 'Fan'],
  ),
  TabooCard(
    word: 'Bus pass',
    tabooWords: ['Ticket', 'Conductor', 'Student', 'Travel', 'Monthly'],
  ),
  TabooCard(
    word: 'Cousin',
    tabooWords: ['Family', 'Wedding', 'Relative', 'Aunty', 'Uncle'],
  ),
  TabooCard(
    word: 'Arrears',
    tabooWords: ['Fail', 'Exam', 'Backlog', 'Semester', 'Retest'],
  ),
  TabooCard(
    word: 'Cricket match',
    tabooWords: ['Bat', 'Ball', 'Six', 'Stadium', 'Team'],
  ),
  TabooCard(
    word: 'Autocorrect',
    tabooWords: ['Phone', 'Typing', 'Wrong', 'Keyboard', 'Text'],
  ),
  TabooCard(
    word: 'Marina Beach',
    tabooWords: ['Chennai', 'Sand', 'Sunset', 'Sea', 'Corn'],
  ),
  TabooCard(
    word: 'Idli',
    tabooWords: ['Sambar', 'Chutney', 'Steamed', 'Breakfast', 'White'],
  ),
  TabooCard(
    word: 'Placement',
    tabooWords: ['Job', 'Interview', 'Company', 'Salary', 'Resume'],
  ),
  TabooCard(
    word: 'Assignment',
    tabooWords: ['Deadline', 'Submit', 'Copy', 'Late', 'Professor'],
  ),
  TabooCard(
    word: 'Charging cable',
    tabooWords: ['Phone', 'Wire', 'Plug', 'Battery', 'Port'],
  ),
  TabooCard(
    word: 'Kabaddi',
    tabooWords: ['Raid', 'Team', 'Breath', 'Chase', 'Court'],
  ),
  TabooCard(
    word: 'Two wheeler',
    tabooWords: ['Bike', 'Helmet', 'Petrol', 'Ride', 'License'],
  ),
  TabooCard(
    word: 'Instagram reel',
    tabooWords: ['Video', 'Post', 'Scroll', 'App', 'Trend'],
  ),
  TabooCard(
    word: 'Mess food',
    tabooWords: ['Hostel', 'Plate', 'Taste', 'Complaint', 'Menu'],
  ),
  TabooCard(
    word: 'Pongal',
    tabooWords: ['Festival', 'Sugarcane', 'Harvest', 'January', 'Kolam'],
  ),
  TabooCard(
    word: 'Group project',
    tabooWords: ['Team', 'Presentation', 'Lazy', 'Deadline', 'Marks'],
  ),
  TabooCard(
    word: 'Umbrella',
    tabooWords: ['Rain', 'Monsoon', 'Wet', 'Handle', 'Fold'],
  ),
  TabooCard(
    word: 'Autograph book',
    tabooWords: ['Farewell', 'Sign', 'Memories', 'Friends', 'School'],
  ),
  TabooCard(
    word: 'Late night study',
    tabooWords: ['Exam', 'Coffee', 'Sleep', 'Books', 'Deadline'],
  ),
  TabooCard(
    word: 'Tuition class',
    tabooWords: ['Teacher', 'Extra', 'Evening', 'Fees', 'Homework'],
  ),
  TabooCard(
    word: 'Selfie',
    tabooWords: ['Camera', 'Phone', 'Pose', 'Photo', 'Front'],
  ),
  TabooCard(
    word: 'Second hand books',
    tabooWords: ['Old', 'Cheap', 'Senior', 'Notes', 'Buy'],
  ),
  TabooCard(
    word: 'Wedding function',
    tabooWords: ['Bride', 'Groom', 'Hall', 'Family', 'Feast'],
  ),
  TabooCard(
    word: 'Movie ticket',
    tabooWords: ['Theatre', 'Show', 'Booking', 'Seat', 'Screen'],
  ),
  TabooCard(
    word: 'Vada',
    tabooWords: ['Fried', 'Snack', 'Round', 'Chutney', 'Tea'],
  ),
  TabooCard(
    word: 'Attendance',
    tabooWords: ['Class', 'Roll call', 'Percentage', 'Absent', 'Signature'],
  ),
  TabooCard(
    word: 'Zoom class',
    tabooWords: ['Online', 'Mute', 'Screen', 'Camera', 'Link'],
  ),
  TabooCard(
    word: 'Kolam',
    tabooWords: ['Rangoli', 'Chalk', 'Doorstep', 'Pattern', 'Morning'],
  ),
  TabooCard(
    word: 'Group study',
    tabooWords: ['Friends', 'Notes', 'Exam', 'Library', 'Doubt'],
  ),
  TabooCard(
    word: 'Data pack',
    tabooWords: ['Recharge', 'Internet', 'Phone', 'GB', 'Expire'],
  ),
  TabooCard(
    word: 'Temple festival',
    tabooWords: ['Procession', 'Crowd', 'Deity', 'Music', 'Prasad'],
  ),
  TabooCard(
    word: 'Canteen',
    tabooWords: ['Snacks', 'College', 'Queue', 'Tea', 'Break'],
  ),
  TabooCard(
    word: 'Traffic jam',
    tabooWords: ['Road', 'Signal', 'Horn', 'Vehicles', 'Stuck'],
  ),
  TabooCard(
    word: 'Report card',
    tabooWords: ['Marks', 'Parents', 'School', 'Grade', 'Sign'],
  ),
  TabooCard(
    word: 'Power bank',
    tabooWords: ['Charge', 'Battery', 'Phone', 'Carry', 'Backup'],
  ),
  TabooCard(
    word: 'Night bus',
    tabooWords: ['Sleeper', 'Journey', 'Ticket', 'Home', 'Travel'],
  ),
];
