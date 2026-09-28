import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'games/battleship/battleship_module.dart';
import 'games/blackjack/blackjack_module.dart';
import 'games/bluff_trivia/bluff_trivia_module.dart';
import 'games/bomb_pass/bomb_pass_module.dart';
import 'games/carrom/carrom_module.dart';
import 'games/categories/categories_module.dart';
import 'games/charades/charades_module.dart';
import 'games/checkers/checkers_module.dart';
import 'games/connect_four/connect_four_module.dart';
import 'games/crazy_eights/crazy_eights_module.dart';
import 'games/dots_and_boxes/dots_and_boxes_module.dart';
import 'games/go_fish/go_fish_module.dart';
import 'games/higher_or_lower/higher_or_lower_module.dart';
import 'games/imposter/imposter_module.dart';
import 'games/most_likely_to/most_likely_to_module.dart';
import 'games/never_have_i_ever/never_have_i_ever_module.dart';
import 'games/pictionary/pictionary_module.dart';
import 'games/ludo/ludo_module.dart';
import 'games/scattergories/scattergories_module.dart';
import 'games/snakes/snakes_module.dart';
import 'games/taboo/taboo_module.dart';
import 'games/tambola/tambola_module.dart';
import 'games/rummy/rummy_module.dart';
import 'games/tic_tac_toe/tic_tac_toe_module.dart';
import 'games/two_truths_and_a_lie/two_truths_and_a_lie_module.dart';
import 'games/uno/uno_module.dart';
import 'games/spyfall/spyfall_module.dart';
import 'games/story_chain/story_chain_module.dart';
import 'games/truth_or_dare/truth_or_dare_module.dart';
import 'games/wavelength/wavelength_module.dart';
import 'games/werewolf/werewolf_module.dart';
import 'games/twenty_questions/twenty_questions_module.dart';
import 'games/who_am_i/who_am_i_module.dart';
import 'games/would_you_rather/would_you_rather_module.dart';
import 'games/yahtzee/yahtzee_module.dart';
import 'session/session_controller.dart';
import 'shell/game_registry.dart';
import 'shell/quick_play_controller.dart';
import 'shell/screens/home_screen.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Party games are played with the phone held upright and passed around.
  // Letting it rotate mid-handover is pure annoyance.
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  final session = SessionController();
  await session.init();
  final quickPlay = QuickPlayController();
  await quickPlay.init();

  runApp(NoSignalApp(session: session, quickPlay: quickPlay));
}

class NoSignalApp extends StatelessWidget {
  final SessionController session;
  final QuickPlayController quickPlay;
  const NoSignalApp({
    super.key,
    required this.session,
    required this.quickPlay,
  });

  /// THE game registry. Adding a game is one import plus one line here.
  static final _registry = GameRegistry([
    imposterModule,
    spyfallModule,
    whoAmIModule,
    twentyQuestionsModule,
    truthOrDareModule,
    neverHaveIEverModule,
    storyChainModule,
    categoriesModule,
    bombPassModule,
    wavelengthModule,
    werewolfModule,
    charadesModule,
    pictionaryModule,
    unoModule,
    rummyModule,
    ludoModule,
    carromModule,
    snakesModule,
    tambolaModule,
    ticTacToeModule,
    connectFourModule,
    checkersModule,
    battleshipModule,
    dotsAndBoxesModule,
    goFishModule,
    crazyEightsModule,
    blackjackModule,
    higherOrLowerModule,
    yahtzeeModule,
    twoTruthsAndALieModule,
    wouldYouRatherModule,
    mostLikelyToModule,
    tabooModule,
    bluffTriviaModule,
    scattergoriesModule,
  ]);

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: session),
        ChangeNotifierProvider.value(value: quickPlay),
        Provider<GameRegistry>.value(value: _registry),
      ],
      child: MaterialApp(
        title: 'No Signal',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.sticker(),
        home: const HomeScreen(),
      ),
    );
  }
}
