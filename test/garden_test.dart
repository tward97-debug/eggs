import 'dart:convert';
import 'dart:math' as math;

import 'package:egg_empire/data/game_data.dart';
import 'package:egg_empire/game/engine.dart';
import 'package:egg_empire/ui/garden_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

const _hour = 3600000;
const _minute = 60000;

void main() {
  late GameData data;
  late GameEngine engine;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    data = await const GameDataLoader().load();
  });

  setUp(() {
    engine = GameEngine(data: data);
    engine.state.cash = 1e9;
    engine.state.highestEggIndex = 2;
  });

  test('a crop grows, is ready for 45 minutes, then withers', () {
    expect(engine.plotStatus(0, 0), PlotStatus.empty);
    expect(engine.plantCrop(0, 'candy_corn', 1000), isTrue);

    expect(engine.plotStatus(0, 1000), PlotStatus.growing);
    expect(engine.plotStatus(0, 1000 + 24 * _hour - 1), PlotStatus.growing);
    expect(engine.plotStatus(0, 1000 + 24 * _hour), PlotStatus.ready);
    expect(
      engine.plotStatus(0, 1000 + 24 * _hour + 45 * _minute - 1),
      PlotStatus.ready,
    );
    expect(
      engine.plotStatus(0, 1000 + 24 * _hour + 45 * _minute),
      PlotStatus.withered,
    );
    // Days later it is still simply withered.
    expect(engine.plotStatus(0, 1000 + 240 * _hour), PlotStatus.withered);
  });

  test('withered crops give nothing and must be cleared to replant', () {
    engine.plantCrop(0, 'candy_corn', 0);
    const late = 25 * _hour;

    expect(engine.harvestPlot(0, late), isFalse);
    expect(engine.plantCrop(0, 'candy_corn', late), isFalse);
    expect(engine.clearPlot(0, late), isTrue);
    expect(engine.gardenBonusUnits, 0);
    expect(engine.cropHarvested('candy_corn'), 0);
    expect(engine.plantCrop(0, 'candy_corn', late), isTrue);
  });

  test('harvesting pays once, however often it is tapped', () {
    engine.plantCrop(0, 'candy_corn', 0);

    expect(engine.harvestPlot(0, 23 * _hour), isFalse);
    expect(engine.harvestPlot(0, 24 * _hour), isTrue);
    expect(engine.harvestPlot(0, 24 * _hour), isFalse);
    expect(engine.gardenBonusUnits, engine.crop('candy_corn').amount);
    expect(engine.cropHarvested('candy_corn'), 1);
  });

  test('a seed costs 90 seconds of base earnings, paid when planting', () {
    engine.state.chickens = 100;
    final cost = engine.seedCost;
    expect(cost, closeTo(engine.incomePerSecondWithoutBoosts * 90, 1e-9));
    expect(cost, greaterThan(0));

    engine.state.cash = cost - 0.01;
    expect(engine.plantCrop(0, 'candy_corn', 0), isFalse);
    engine.state.cash = cost;
    expect(engine.plantCrop(0, 'candy_corn', 0), isTrue);
    expect(engine.state.cash, closeTo(0, 1e-9));
    // An occupied plot cannot be planted twice.
    engine.state.cash = cost;
    expect(engine.plantCrop(0, 'candy_corn', 0), isFalse);
    expect(engine.plantCrop(99, 'candy_corn', 0), isFalse);
  });

  test('running chickens and boosts do not raise the seed price', () {
    engine.state.chickens = 100;
    final base = engine.seedCost;
    engine.state.runningChickenBatches.add(
      const RunningChickenBatch(chickens: 50, secondsRemaining: 10),
    );
    engine.state.activeBoostSeconds['best_bird_feed'] = 600;
    engine.state.activeBoostMultipliers['best_bird_feed'] = 50;

    expect(
      engine.cashPerSecond,
      greaterThan(engine.incomePerSecondWithoutBoosts),
    );
    expect(engine.seedCost, base);
  });

  test('Candy Corn and every utility crop are available from the start', () {
    expect(
      data.garden.crops.map((crop) => crop.id),
      ['candy_corn', 'feed_grain', 'prism_flower', 'beacon_bloom', 'soul_root'],
    );
    for (final crop in data.garden.crops) {
      expect(engine.isCropUnlocked(crop), isTrue, reason: crop.id);
      expect(engine.isCropRetired(crop), isFalse, reason: crop.id);
    }
  });

  test('the Garden opens the first time the third egg is reached', () {
    final fresh = GameEngine(data: data)..state.cash = 1e9;
    expect(fresh.isGardenUnlocked, isFalse);
    expect(fresh.plantCrop(0, 'candy_corn', 0), isFalse);

    fresh.state.highestEggIndex = 1;
    expect(fresh.isGardenUnlocked, isFalse);
    fresh.state.eggIndex = 1;
    fresh.state.chickens = 1e15;
    fresh.state.cashEarnedThisRun = 1e40;
    fresh.state.cashEarnedThisPrestige = 1e40;
    expect(fresh.ascend(), isTrue);
    expect(fresh.state.eggIndex, 2);
    expect(fresh.isGardenUnlocked, isTrue);

    // Prestige sends the farm back to the first egg; the Garden stays open,
    // also after a save.
    fresh.prestige();
    expect(fresh.state.eggIndex, 0);
    expect(fresh.isGardenUnlocked, isTrue);
    final json =
        jsonDecode(jsonEncode(fresh.state.toJson())) as Map<String, Object?>;
    expect(GameState.fromJson(json, data).highestEggIndex, 2);
  });

  test('older saves keep the Garden open for players who used it', () {
    final json = jsonDecode(jsonEncode(GameState.newGame().toJson()))
        as Map<String, Object?>;
    json.remove('highestEggIndex');
    expect(GameState.fromJson(json, data).highestEggIndex, 0);

    // Harvests of a crop that has since been removed still count as use.
    json['garden'] = {
      'harvested': {'corn': 3},
    };
    expect(GameState.fromJson(json, data).highestEggIndex, 2);
  });

  test('extra plots cost 5 to 1000 Golden Eggs in a straight line', () {
    expect(engine.gardenPlotCount, 8);
    expect(engine.buyPlot(), isFalse);

    engine.state.goldenEggs = 1e6;
    final prices = <double>[];
    while (engine.nextPlotPrice.isFinite) {
      prices.add(engine.nextPlotPrice);
      expect(engine.buyPlot(), isTrue);
    }

    expect(prices, hasLength(16));
    expect(prices.first, 5);
    expect(prices.last, closeTo(1000, 1e-9));
    expect(prices[1] - prices[0], closeTo(prices[15] - prices[14], 1e-9));
    expect(engine.gardenPlotCount, 24);
    expect(engine.buyPlot(), isFalse);
    expect(
      engine.state.goldenEggs,
      closeTo(1e6 - prices.reduce((a, b) => a + b), 1e-6),
    );
  });

  test('a year of daily Candy Corn on 8 plots is worth 240 Prophecy Eggs', () {
    engine.state.soulEggs = 10;
    final before = engine.earningsMultiplier - 1;
    engine.state.garden.harvested['candy_corn'] = 8 * 365;

    final ratio = (engine.earningsMultiplier - 1) / before;
    expect(ratio / math.pow(1.05, 240), closeTo(1, 0.01));
  });

  test('utility crops put the garden-only boost in the boost menu', () {
    final best = engine.boostOptions('best_bird_feed').last;
    expect(best.gardenOnly, isTrue);
    expect(best.multiplier, 50);
    expect(best.durationSeconds, 20 * 60);
    // It can no longer be bought with Golden Eggs.
    engine.state.goldenEggs = 1e9;
    expect(engine.buyBoost('best_bird_feed', best.id), isFalse);
    expect(engine.useGardenBoost('best_bird_feed'), isFalse);

    engine.plantCrop(0, 'feed_grain', 0);
    expect(engine.harvestPlot(0, 24 * _hour), isTrue);
    expect(engine.ownedGardenBoosts('best_bird_feed'), 1);

    expect(engine.useGardenBoost('best_bird_feed'), isTrue);
    expect(engine.ownedGardenBoosts('best_bird_feed'), 0);
    expect(engine.activeBoostMultiplier('earnings'), best.multiplier);
    expect(
      engine.state.activeBoostSeconds['best_bird_feed'],
      best.durationSeconds,
    );
  });

  test('prestige and egg upgrades keep the garden and running boosts', () {
    engine.plantCrop(0, 'soul_root', 0);
    engine.plantCrop(1, 'candy_corn', 0);
    engine.state.garden.boosts['tachyon_prism'] = 2;
    engine.useGardenBoost('tachyon_prism');

    engine.prestige();

    expect(engine.state.garden.planted.keys, [0, 1]);
    expect(engine.ownedGardenBoosts('tachyon_prism'), 1);
    expect(engine.state.activeBoostSeconds['tachyon_prism'], 20 * 60);
    expect(engine.state.activeBoostMultipliers['tachyon_prism'], 1000);
  });

  test('harvest all and replant same work across plots', () {
    for (var plot = 0; plot < 3; plot++) {
      engine.plantCrop(plot, 'candy_corn', plot * 30 * _minute);
    }
    // Plot 0 has withered, plot 1 is ready, plot 2 is still growing.
    const now = 24 * _hour + 50 * _minute;

    expect(engine.harvestAll(now), 1);
    expect(engine.cropHarvested('candy_corn'), 1);
    expect(engine.plotStatus(0, now), PlotStatus.empty);
    expect(engine.plotStatus(2, now), PlotStatus.growing);

    expect(engine.replantAll(now), 2);
    expect(engine.plotStatus(0, now), PlotStatus.growing);
    expect(engine.plotStatus(3, now), PlotStatus.empty);
  });

  test('garden time never runs backwards', () {
    final noon = DateTime.utc(2026, 1, 1, 12);
    final now = engine.gardenNow(noon);

    expect(engine.gardenNow(noon.subtract(const Duration(hours: 5))), now);
    expect(
      engine.gardenNow(noon.add(const Duration(hours: 1))),
      now + _hour,
    );
  });

  test('garden data survives a save and old saves load without it', () {
    engine.state.goldenEggs = 100;
    engine.buyPlot();
    engine.plantCrop(8, 'candy_corn', 1234);
    engine.state.garden.harvested['candy_corn'] = 7;
    engine.state.garden.boosts['soul_beacon'] = 3;
    engine.gardenNow(DateTime.utc(2026));

    final json =
        jsonDecode(jsonEncode(engine.state.toJson())) as Map<String, Object?>;
    final restored = GameState.fromJson(json, data).garden;
    expect(restored.extraPlots, 1);
    expect(restored.planted[8]!.cropId, 'candy_corn');
    expect(restored.planted[8]!.plantedAtMs, 1234);
    expect(restored.lastCrops[8], 'candy_corn');
    expect(restored.harvested['candy_corn'], 7);
    expect(restored.boosts['soul_beacon'], 3);
    expect(restored.lastSeenMs, engine.state.garden.lastSeenMs);

    // A save written before the Garden (with its old Prophecy Egg count).
    json
      ..remove('garden')
      ..['prophecyEggs'] = 4;
    final old = GameState.fromJson(json, data);
    expect(old.garden.planted, isEmpty);
    expect(old.garden.extraPlots, 0);
  });

  test('alerts fire when a batch ripens and 15 minutes before it withers', () {
    engine.plantCrop(0, 'candy_corn', 0);
    engine.plantCrop(1, 'candy_corn', 0);
    engine.plantCrop(2, 'feed_grain', _hour);

    final alerts = gardenAlerts(engine);

    expect(alerts.map((alert) => alert.atMs), [
      24 * _hour,
      24 * _hour + 30 * _minute,
      25 * _hour,
      25 * _hour + 30 * _minute,
    ]);
    expect(alerts.first.body, contains('2 crops are ready'));
  });
}
