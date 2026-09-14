// PURE DART. No Flutter imports.
import 'dart:math';

/// A place, and the people you would actually find there.
///
/// Roles matter more than they look. Without one, everybody answers as a
/// generic visitor and the questions flatten into "is it hot there?", which the
/// spy survives forever. *Conductor* on a *Town bus* gives a person answers
/// with a specific texture the spy cannot fake, without naming the place.
///
/// Each list mixes the obvious with the sideways — *Driver* and *Someone
/// hanging out of the door* — so the table cannot read the location off a
/// single role.
class SpyLocation {
  final String name;
  final List<String> roles;

  const SpyLocation({required this.name, required this.roles});
}

/// 30 places, 7 roles each.
///
/// Localised for Tamil Nadu. The test of a good entry here is whether you can
/// picture the room: everybody knows exactly who is standing where in a
/// *Ration shop* or at a *Temple festival*, and that shared picture is what
/// makes the questioning work.
///
/// Seven roles is the floor — it covers a group of eight without anybody
/// doubling up, and every list is exactly that long so no location is quietly
/// worse than another.
const kSpyLocations = <SpyLocation>[
  SpyLocation(
    name: 'Town bus',
    roles: [
      'Driver',
      'Conductor',
      'Daily passenger',
      'Student with a bus pass',
      'Someone hanging out of the door',
      'Person with too many bags',
      'Passenger who missed their stop',
    ],
  ),
  SpyLocation(
    name: 'Tea shop',
    roles: [
      'Owner',
      'Kitchen boy',
      'Morning regular',
      'Man reading the newspaper',
      'Person arguing about politics',
      'Someone waiting for a friend',
      'Customer who never pays on time',
    ],
  ),
  SpyLocation(
    name: 'Hostel',
    roles: [
      'Warden',
      'First year student',
      'Final year student',
      'Mess cook',
      'Night watchman',
      'Someone hiding from the warden',
      'Student who never goes to class',
    ],
  ),
  SpyLocation(
    name: 'Marina Beach',
    roles: [
      'Sundal seller',
      'Horse ride man',
      'Couple sitting far apart',
      'Fisherman',
      'Morning walker',
      'Balloon shooting stall owner',
      'Child crying for ice cream',
    ],
  ),
  SpyLocation(
    name: 'Wedding hall',
    roles: [
      'Bride',
      'Groom',
      'Photographer',
      'Cook',
      'Uncle who knows everyone',
      'Guest who came only to eat',
      'Child running between chairs',
    ],
  ),
  SpyLocation(
    name: 'Government hospital',
    roles: [
      'Doctor',
      'Nurse',
      'Patient',
      'Person in the queue since morning',
      'Ambulance driver',
      'Worried relative',
      'Medical student',
    ],
  ),
  SpyLocation(
    name: 'Ration shop',
    roles: [
      'Shop keeper',
      'Person with the card',
      'Person who forgot the card',
      'Someone counting change',
      'Person complaining about the weight',
      'Helper filling bags',
      'Neighbour who came to chat',
    ],
  ),
  SpyLocation(
    name: 'Temple festival',
    roles: [
      'Priest',
      'Drummer',
      'Person carrying the pot',
      'Flower seller',
      'Someone giving out prasadam',
      'Child on a shoulder',
      'Person filming everything on a phone',
    ],
  ),
  SpyLocation(
    name: 'Cinema hall',
    roles: [
      'Ticket counter person',
      'Popcorn seller',
      'Front row fan whistling',
      'Person on a first date',
      'Someone answering their phone loudly',
      'Cleaner',
      'Late arrival blocking the screen',
    ],
  ),
  SpyLocation(
    name: 'Exam hall',
    roles: [
      'Invigilator',
      'Student who studied everything',
      'Student who studied nothing',
      'Person asking for extra sheets',
      'Someone finishing in thirty minutes',
      'Student looking around',
      'Person who forgot their hall ticket',
    ],
  ),
  SpyLocation(
    name: 'Fish market',
    roles: [
      'Seller shouting prices',
      'Buyer bargaining hard',
      'Ice supplier',
      'Cat waiting nearby',
      'Person cleaning the catch',
      'Customer who came too late',
      'Boy carrying baskets',
    ],
  ),
  SpyLocation(
    name: 'Barber shop',
    roles: [
      'Man with the scissors',
      'Boy sweeping hair',
      'Customer in the chair',
      'Person waiting on the bench',
      'Child getting a first haircut',
      'Man who wants a different style',
      'Regular who only comes for a shave',
    ],
  ),
  SpyLocation(
    name: 'Railway station',
    roles: [
      'Ticket checker',
      'Announcer',
      'Coolie',
      'Tea seller on the platform',
      'Family with too much luggage',
      'Person running for the train',
      'Someone sleeping on a bench',
    ],
  ),
  SpyLocation(
    name: 'Cricket ground',
    roles: [
      'Batsman',
      'Bowler',
      'Umpire',
      'Person keeping score',
      'Fielder who is not paying attention',
      'Someone fetching the ball',
      'Friend who only came to watch',
    ],
  ),
  SpyLocation(
    name: 'Petrol bunk',
    roles: [
      'Person filling the tank',
      'Cashier',
      'Customer paying by phone',
      'Person checking tyre air',
      'Someone asking for directions',
      'Manager',
      'Bike rider in a hurry',
    ],
  ),
  SpyLocation(
    name: 'Silk shop',
    roles: [
      'Salesman pulling out saris',
      'Customer who cannot decide',
      'Cashier',
      'Boy folding everything back',
      'Mother buying for a wedding',
      'Security guard',
      'Bored husband',
    ],
  ),
  SpyLocation(
    name: 'Ooty hill station',
    roles: [
      'Tourist taking photos',
      'Boat ride operator',
      'Tea estate worker',
      'Corn seller',
      'Shivering visitor',
      'Guide',
      'Driver waiting near the van',
    ],
  ),
  SpyLocation(
    name: 'Police station',
    roles: [
      'Inspector',
      'Constable at the desk',
      'Person filing a complaint',
      'Lawyer',
      'Someone who lost a phone',
      'Person waiting for news',
      'Reporter',
    ],
  ),
  SpyLocation(
    name: 'College canteen',
    roles: [
      'Cook',
      'Cashier',
      'Student with no money',
      'Group taking one table',
      'Person eating alone quickly',
      'Staff member',
      'Someone cutting the line',
    ],
  ),
  SpyLocation(
    name: 'Auto stand',
    roles: [
      'Driver waiting for a fare',
      'Passenger arguing about the price',
      'Driver washing his vehicle',
      'Person asking for directions',
      'Tea seller doing the rounds',
      'Union man',
      'Customer in a hurry',
    ],
  ),
  SpyLocation(
    name: 'Zoo',
    roles: [
      'Keeper',
      'Vet',
      'School group leader',
      'Ticket seller',
      'Child pointing at everything',
      'Photographer with a huge lens',
      'Person eating in front of the monkeys',
    ],
  ),
  SpyLocation(
    name: 'Aeroplane',
    roles: [
      'Pilot',
      'Cabin crew',
      'Window seat passenger',
      'Nervous first flyer',
      'Crying baby',
      'Person in the middle seat',
      'Passenger who wants more food',
    ],
  ),
  SpyLocation(
    name: 'Construction site',
    roles: [
      'Site supervisor',
      'Mason',
      'Electrician',
      'Safety inspector',
      'Tea seller',
      'Person mixing cement',
      'Curious passer-by',
    ],
  ),
  SpyLocation(
    name: 'Vegetable market',
    roles: [
      'Seller weighing things',
      'Customer squeezing every tomato',
      'Person pushing a cart',
      'Shopper with a big bag',
      'Boy arranging the display',
      'Someone asking for free coriander',
      'Person who came for one onion',
    ],
  ),
  SpyLocation(
    name: 'Gym',
    roles: [
      'Trainer',
      'Person lifting too much weight',
      'New joiner',
      'Receptionist',
      'Someone only using their phone',
      'Regular who is always there',
      'Person waiting for a machine',
    ],
  ),
  SpyLocation(
    name: 'Library',
    roles: [
      'Librarian',
      'Student cramming',
      'Person sleeping on a book',
      'Shelf arranger',
      'Someone using the free fan',
      'Person whispering too loudly',
      'Reader who never returns books',
    ],
  ),
  SpyLocation(
    name: 'Village pond',
    roles: [
      'Person washing clothes',
      'Boy swimming',
      'Cattle drinking water',
      'Fisherman with a net',
      'Old man sitting on the steps',
      'Woman filling pots',
      'Child throwing stones',
    ],
  ),
  SpyLocation(
    name: 'Bakery',
    roles: [
      'Baker',
      'Counter person',
      'Child choosing a cake',
      'Customer buying a birthday cake',
      'Delivery boy',
      'Person who only wants bread',
      'Someone smelling everything',
    ],
  ),
  SpyLocation(
    name: 'Court',
    roles: [
      'Judge',
      'Lawyer',
      'Witness',
      'Clerk writing everything',
      'Person waiting all day',
      'Police escort',
      'Family in the back row',
    ],
  ),
  SpyLocation(
    name: 'Rooftop party',
    roles: [
      'Person controlling the music',
      'Someone cooking on a small stove',
      'Neighbour complaining about noise',
      'Person taking photos',
      'Friend who arrived first',
      'Person sitting alone at the edge',
      'Person fixing the lights',
    ],
  ),
];

/// How many locations the table can see at once.
///
/// The board is a *subset*, drawn per round. The list stays on screen for the
/// whole game and the spy guesses from it, so it has to be readable on a
/// phone: thirty chips is a wall of text, twelve is a list you can reason
/// about. Growing the bank therefore makes rounds more varied without making
/// any single round harder to read.
const kSpyBoardSize = 12;

/// Build one round's board: [kSpyBoardSize] locations including [mustInclude].
///
/// Takes the seeded [rng] so the board is part of the reproducible deal. If the
/// true location were not forced in, the spy could not guess correctly at all.
List<String> buildSpyBoard(Random rng, SpyLocation mustInclude) {
  final others =
      kSpyLocations
          .where((l) => l.name != mustInclude.name)
          .map((l) => l.name)
          .toList()
        ..shuffle(rng);

  final board = [mustInclude.name, ...others.take(kSpyBoardSize - 1)]
    ..shuffle(rng);

  return board;
}

/// Every location name. Used by tests; a round always plays off a board.
List<String> get kAllSpyLocationNames => [
  for (final l in kSpyLocations) l.name,
];
