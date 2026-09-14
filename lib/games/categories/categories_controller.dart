import '../../shell/game_controller.dart';
import 'categories_engine.dart';
import 'categories_state.dart';

class CategoriesController
    extends GameController<CategoriesState, CategoriesMove, CategoriesView> {
  CategoriesController({required super.setup})
    : super(engine: const CategoriesEngine());

  CategoriesPhase get phase => state.phase;
}
