import { GameEngine } from './gameEngine.ts';
import { CardColor } from './types.ts';

function pickBestWildColor(handColors: CardColor[]): CardColor {
  const counts: Record<number, number> = { 1: 0, 2: 0, 3: 0, 4: 0 };
  for (const clr of handColors) {
    if (clr >= 1 && clr <= 4) {
      counts[clr] += 1;
    }
  }
  let bestColor: CardColor = 1;
  let maxCount = -1;
  for (const clr of [1, 2, 3, 4] as CardColor[]) {
    if (counts[clr] > maxCount) {
      maxCount = counts[clr];
      bestColor = clr;
    }
  }
  return maxCount > 0 ? bestColor : ((Math.floor(Math.random() * 4) + 1) as CardColor);
}

export function performBotTurnStep(engine: GameEngine, botId: number): void {
  if (engine.isGameOver) return;

  // Handle pending blind trade targeting this bot
  if (engine.pendingTrade && engine.pendingTrade.toId === botId) {
    const bot = engine.findPlayer(botId);
    if (!bot) return;
    const unlocked = bot.hand.filter((c) => !c.isTradeLocked);
    if (unlocked.length === 0) {
      engine.respondTrade(botId, false);
      return;
    }
    const accept = Math.random() < 0.75;
    if (accept) {
      const chosen = unlocked[Math.floor(Math.random() * unlocked.length)];
      engine.respondTrade(botId, true, chosen.id);
    } else {
      engine.respondTrade(botId, false);
    }
    return;
  }

  const current = engine.getCurrentPlayer();
  if (!current || current.id !== botId) return;

  const botHand = current.hand;

  // 1. Handle active +2 penalty
  if (engine.pendingPenaltyType === 13) {
    if (engine.settings.enableStacking) {
      const plusTwo = botHand.find((c) => c.weight === 13);
      if (plusTwo) {
        if (botHand.length === 2) engine.callUno(botId);
        engine.playCard(botId, plusTwo.id);
        return;
      }
    }

    if (!engine.settings.enableOpenMarket) {
      engine.drawMarketCard(botId, 0);
      return;
    }

    // Take required +2 penalty cards from market
    let guard = 0;
    while (engine.pendingPenaltyType === 13 && engine.tableCards.length > 0 && guard < 20) {
      guard += 1;
      const res = engine.drawMarketCard(botId, 0);
      if (res.penaltyCleared || !res.success) break;
    }
    return;
  }

  // 2. Handle active +4 penalty
  if (engine.pendingPenaltyType === 14) {
    if (engine.settings.enableStacking) {
      const plusFour = botHand.find((c) => c.weight === 14);
      if (plusFour) {
        if (botHand.length === 2) engine.callUno(botId);
        const bestColor = pickBestWildColor(botHand.map((c) => c.clr));
        engine.playCard(botId, plusFour.id, bestColor);
        return;
      }
    }
    engine.drawMarketCard(botId, 0);
    return;
  }

  // 3. Try playing from hand
  for (const card of botHand) {
    const check = engine.canPlayCard(botId, card);
    if (check.can) {
      if (botHand.length === 2) {
        engine.callUno(botId);
      }
      const chosenColor =
        card.weight === 12 || card.weight === 14
          ? pickBestWildColor(botHand.filter((c) => c.id !== card.id).map((c) => c.clr))
          : 1;
      engine.playCard(botId, card.id, chosenColor);
      return;
    }
  }

  // 4. Try playing from open market
  if (engine.settings.enableOpenMarket) {
    for (let i = 0; i < engine.tableCards.length; i++) {
      const tc = engine.tableCards[i];
      const check = engine.canPlayCard(botId, tc);
      if (check.can) {
        const takeRes = engine.drawMarketCard(botId, i);
        if (takeRes.success) {
          const chosenColor =
            tc.weight === 12 || tc.weight === 14
              ? pickBestWildColor(botHand.map((c) => c.clr))
              : 1;
          engine.playCard(botId, tc.id, chosenColor);
          return;
        }
      }
    }

    // 5. No playable card: take first open market card and pass
    if (engine.tableCards.length > 0) {
      const takeRes = engine.drawMarketCard(botId, 0);
      if (takeRes.success) {
        engine.passTurn(botId);
      }
    }
    return;
  }

  // Closed deck fallback
  const takeRes = engine.drawMarketCard(botId, 0);
  if (takeRes.success && engine.takenFromTableThisTurn) {
    const drawn = engine.takenFromTableThisTurn;
    const check = engine.canPlayCard(botId, drawn);
    if (check.can) {
      const chosenColor =
        drawn.weight === 12 || drawn.weight === 14
          ? pickBestWildColor(botHand.map((c) => c.clr))
          : 1;
      engine.playCard(botId, drawn.id, chosenColor);
    } else {
      engine.passTurn(botId);
    }
  }
}
