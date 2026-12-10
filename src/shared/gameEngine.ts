import {
  Card,
  CardColor,
  ClientGameState,
  defaultRoomSettings,
  GameLogEntry,
  GameStateSnapshot,
  getCardDisplayName,
  PendingTrade,
  Player,
  PlayerResult,
  RoomSettings,
} from './types.ts';

let idCounter = 0;

export function createCard(clr: CardColor, weight: number, id?: string, isTradeLocked = false): Card {
  idCounter += 1;
  return {
    id: id || `card_${clr}_${weight}_${Date.now()}_${idCounter}_${Math.floor(Math.random() * 100000)}`,
    clr,
    weight,
    isTradeLocked,
  };
}

function shuffle<T>(arr: T[]): T[] {
  const copy = [...arr];
  for (let i = copy.length - 1; i > 0; i--) {
    const j = Math.floor(Math.random() * (i + 1));
    [copy[i], copy[j]] = [copy[j], copy[i]];
  }
  return copy;
}

export class GameEngine {
  settings: RoomSettings;
  players: Player[] = [];
  deck: Card[] = [];
  playedCards: Card[] = [];
  currentCard: Card | null = null;
  tableCards: Card[] = [];

  turnIndex = 0;
  direction: 1 | -1 = 1;

  pendingPenaltyType: 0 | 13 | 14 = 0;
  stackedPenaltyCount = 0;
  plusTwoTakenThisPenalty = 0;

  takenFromTableThisTurn: Card | null = null;
  pendingTrade: PendingTrade | null = null;
  rejectedTradesThisTurn: Record<number, number[]> = {};

  finishedPlayers: number[] = [];
  isGameOver = false;
  unoCalled: Record<number, boolean> = {};
  actionLog: GameLogEntry[] = [];

  constructor(roomSettings?: Partial<RoomSettings>) {
    this.settings = { ...defaultRoomSettings(), ...roomSettings };
  }

  private log(text: string): void {
    this.actionLog.push({
      id: `log_${Date.now()}_${Math.random().toString(36).slice(2, 7)}`,
      text,
      timestamp: Date.now(),
    });
    if (this.actionLog.length > 30) {
      this.actionLog = this.actionLog.slice(-30);
    }
  }

  setupGame(playerList: Array<{ id: number; name: string; isBot?: boolean }>): void {
    this.players = [];
    this.deck = [];
    this.playedCards = [];
    this.tableCards = [];
    this.finishedPlayers = [];
    this.pendingTrade = null;
    this.rejectedTradesThisTurn = {};
    this.unoCalled = {};
    this.actionLog = [];

    this.turnIndex = 0;
    this.direction = 1;
    this.pendingPenaltyType = 0;
    this.stackedPenaltyCount = 0;
    this.plusTwoTakenThisPenalty = 0;
    this.takenFromTableThisTurn = null;
    this.isGameOver = false;

    for (const pInfo of playerList) {
      this.players.push({
        id: Number(pInfo.id),
        name: String(pInfo.name || 'Player'),
        hand: [],
        finishedRank: 0,
        isBot: Boolean(pInfo.isBot),
      });
    }

    this.createDeck();
    this.deck = shuffle(this.deck);
    this.dealInitialHands();
    this.spawnTableCards();
    this.setStartCard();

    if (this.currentCard) {
      this.log(`Match started · Opening card: ${getCardDisplayName(this.currentCard)}`);
    }
  }

  private createDeck(): void {
    this.deck = [];
    for (const clr of [1, 2, 3, 4] as CardColor[]) {
      this.deck.push(createCard(clr, 0));
      for (let repeat = 0; repeat < 2; repeat++) {
        for (let num = 1; num <= 9; num++) {
          this.deck.push(createCard(clr, num));
        }
        this.deck.push(createCard(clr, 10)); // Reverse
        this.deck.push(createCard(clr, 11)); // Block
        this.deck.push(createCard(clr, 13)); // +2
      }
    }
    for (let i = 0; i < 4; i++) {
      this.deck.push(createCard(0, 12)); // Wild
      this.deck.push(createCard(0, 14)); // +4
    }
  }

  drawFromDeck(): Card {
    if (this.deck.length === 0) {
      if (this.playedCards.length > 1) {
        const topCard = this.playedCards.pop()!;
        // Reset Wild/Wild+4 colors back to 0 when reshuffling
        this.deck = shuffle(
          this.playedCards.map((c) => ({
            ...c,
            clr: c.weight === 12 || c.weight === 14 ? 0 : c.clr,
            isTradeLocked: false,
          }))
        );
        this.playedCards = [topCard];
      } else {
        const randomColor = (Math.floor(Math.random() * 4) + 1) as CardColor;
        const randomWeight = Math.floor(Math.random() * 10);
        return createCard(randomColor, randomWeight);
      }
    }
    return this.deck.pop()!;
  }

  private dealInitialHands(): void {
    for (let i = 0; i < 7; i++) {
      for (const p of this.players) {
        p.hand.push(this.drawFromDeck());
      }
    }
  }

  private spawnTableCards(): void {
    this.tableCards = [];
    if (!this.settings.enableOpenMarket) return;
    for (let i = 0; i < 3; i++) {
      this.tableCards.push(this.drawFromDeck());
    }
  }

  private setStartCard(): void {
    this.currentCard = null;
    for (let i = this.deck.length - 1; i >= 0; i--) {
      if (this.deck[i].weight <= 9) {
        this.currentCard = this.deck[i];
        this.deck.splice(i, 1);
        break;
      }
    }
    if (!this.currentCard) {
      this.currentCard = this.drawFromDeck();
    }
    this.playedCards.push(this.currentCard);
  }

  getActivePlayers(): Player[] {
    return this.players.filter((p) => p.finishedRank === 0);
  }

  getCurrentPlayer(): Player | null {
    if (this.players.length === 0) return null;
    return this.players[this.turnIndex] ?? null;
  }

  findPlayer(playerId: number): Player | null {
    return this.players.find((p) => p.id === playerId) ?? null;
  }

  getCardById(playerId: number, cardId: string): Card | null {
    const p = this.findPlayer(playerId);
    if (!p) return null;
    return p.hand.find((c) => c.id === cardId) ?? null;
  }

  canPlayCard(playerId: number, card: Card): { can: boolean; reason: string } {
    if (this.isGameOver) {
      return { can: false, reason: 'Game is over' };
    }
    const p = this.findPlayer(playerId);
    if (!p || p.finishedRank > 0) {
      return { can: false, reason: 'Player not active' };
    }
    const current = this.getCurrentPlayer();
    if (!current || current.id !== playerId) {
      return { can: false, reason: 'Not your turn' };
    }
    if (this.pendingTrade) {
      return { can: false, reason: 'Resolve pending trade first' };
    }

    if (this.pendingPenaltyType === 13) {
      if (this.settings.enableStacking && card.weight === 13) {
        return { can: true, reason: '' };
      }
      return { can: false, reason: 'Must stack +2 or draw penalty' };
    }

    if (this.pendingPenaltyType === 14) {
      if (this.settings.enableStacking && card.weight === 14) {
        return { can: true, reason: '' };
      }
      return { can: false, reason: 'Must stack +4 or draw penalty' };
    }

    if (this.takenFromTableThisTurn) {
      if (card.id !== this.takenFromTableThisTurn.id) {
        return { can: false, reason: 'Can only play the card just taken' };
      }
    }

    if (card.weight === 12 || card.weight === 14) {
      return { can: true, reason: '' };
    }
    if (this.currentCard && card.clr === this.currentCard.clr) {
      return { can: true, reason: '' };
    }
    if (this.currentCard && card.weight === this.currentCard.weight) {
      return { can: true, reason: '' };
    }

    return { can: false, reason: 'Card does not match color or value' };
  }

  playCard(
    playerId: number,
    cardId: string,
    chosenColor: CardColor = 1
  ): { success: boolean; reason?: string; finished?: boolean; gameOver?: boolean } {
    const card = this.getCardById(playerId, cardId);
    if (!card) {
      return { success: false, reason: 'Card not found' };
    }

    const check = this.canPlayCard(playerId, card);
    if (!check.can) {
      return { success: false, reason: check.reason };
    }

    const p = this.findPlayer(playerId)!;
    const cardIdx = p.hand.findIndex((c) => c.id === cardId);
    p.hand.splice(cardIdx, 1);

    if (card.weight === 12 || card.weight === 14) {
      card.clr = chosenColor >= 1 && chosenColor <= 4 ? chosenColor : 1;
    }

    this.currentCard = card;
    this.playedCards.push(card);
    this.takenFromTableThisTurn = null;
    this.log(`${p.name} played ${getCardDisplayName(card)}`);

    // UNO penalty check when dropping to 1 card without calling UNO
    if (p.hand.length === 1 && !this.unoCalled[playerId]) {
      p.hand.push(this.drawFromDeck());
      p.hand.push(this.drawFromDeck());
      this.log(`${p.name} forgot to call UNO! Drew 2 penalty cards`);
    }

    if (p.hand.length === 0) {
      this.handlePlayerFinish(p);
      if (this.isGameOver) {
        return { success: true, finished: true, gameOver: true };
      }
      this.advanceTurn(1);
      return { success: true, finished: true };
    }

    let skipTurnAdvance = false;
    if (card.weight === 13) {
      this.pendingPenaltyType = 13;
      this.stackedPenaltyCount = this.settings.enableStacking ? this.stackedPenaltyCount + 2 : 2;
      this.plusTwoTakenThisPenalty = 0;
    } else if (card.weight === 14) {
      this.pendingPenaltyType = 14;
      this.stackedPenaltyCount = this.settings.enableStacking ? this.stackedPenaltyCount + 4 : 4;
    } else if (card.weight === 10) {
      const activeCount = this.getActivePlayers().length;
      if (activeCount > 2) {
        this.direction = this.direction === 1 ? -1 : 1;
      } else {
        // In 2-player UNO, Reverse acts as Skip
        this.advanceTurn(2);
        skipTurnAdvance = true;
      }
    } else if (card.weight === 11) {
      this.advanceTurn(2);
      skipTurnAdvance = true;
    }

    if (!skipTurnAdvance) {
      this.advanceTurn(1);
    }

    return { success: true };
  }

  drawMarketCard(
    playerId: number,
    tableIndex: number
  ): { success: boolean; reason?: string; penaltyCleared?: boolean; cardTaken?: string } {
    if (this.isGameOver) {
      return { success: false, reason: 'Game over' };
    }
    const current = this.getCurrentPlayer();
    if (!current || current.id !== playerId) {
      return { success: false, reason: 'Not your turn' };
    }
    if (this.pendingTrade) {
      return { success: false, reason: 'Resolve pending trade first' };
    }

    const p = this.findPlayer(playerId)!;

    // Closed deck fallback if open market is disabled
    if (!this.settings.enableOpenMarket) {
      if (this.pendingPenaltyType === 13 || this.pendingPenaltyType === 14) {
        const count = this.stackedPenaltyCount;
        for (let i = 0; i < count; i++) {
          p.hand.push(this.drawFromDeck());
        }
        this.log(`${p.name} drew ${count} penalty cards`);
        this.pendingPenaltyType = 0;
        this.stackedPenaltyCount = 0;
        this.plusTwoTakenThisPenalty = 0;
        this.advanceTurn(1);
        return { success: true, penaltyCleared: true };
      }

      if (this.takenFromTableThisTurn) {
        return { success: false, reason: 'Already drew a card this turn' };
      }
      const drawnCard = this.drawFromDeck();
      p.hand.push(drawnCard);
      this.takenFromTableThisTurn = drawnCard;
      this.log(`${p.name} drew a card from deck`);
      return { success: true, cardTaken: drawnCard.id };
    }

    if (tableIndex < 0 || tableIndex >= this.tableCards.length) {
      return { success: false, reason: 'Invalid market slot' };
    }

    if (this.pendingPenaltyType === 13) {
      const card = this.tableCards.splice(tableIndex, 1)[0];
      p.hand.push(card);
      this.plusTwoTakenThisPenalty += 1;

      if (this.settings.instantMarketRefill) {
        this.tableCards.splice(tableIndex, 0, this.drawFromDeck());
      }

      if (this.plusTwoTakenThisPenalty >= this.stackedPenaltyCount) {
        const total = this.stackedPenaltyCount;
        this.pendingPenaltyType = 0;
        this.stackedPenaltyCount = 0;
        this.plusTwoTakenThisPenalty = 0;
        if (!this.settings.instantMarketRefill) {
          this.refillTableCards();
        }
        this.log(`${p.name} took +${total} penalty from market`);
        this.advanceTurn(1);
        return { success: true, penaltyCleared: true };
      }

      if (this.tableCards.length === 0) {
        this.refillTableCards();
      }
      return { success: true, penaltyCleared: false };
    }

    if (this.pendingPenaltyType === 14) {
      const total = this.stackedPenaltyCount;
      let takenCount = 0;
      while (this.tableCards.length > 0 && takenCount < total) {
        p.hand.push(this.tableCards.pop()!);
        takenCount += 1;
      }
      const extraNeeded = Math.max(0, total - takenCount);
      for (let i = 0; i < extraNeeded; i++) {
        p.hand.push(this.drawFromDeck());
      }
      this.pendingPenaltyType = 0;
      this.stackedPenaltyCount = 0;
      this.plusTwoTakenThisPenalty = 0;
      this.refillTableCards();
      this.log(`${p.name} took +${total} Wild penalty`);
      this.advanceTurn(1);
      return { success: true, penaltyCleared: true };
    }

    if (this.takenFromTableThisTurn) {
      return { success: false, reason: 'Already took a card from the market' };
    }

    const takenCard = this.tableCards[tableIndex];
    p.hand.push(takenCard);
    this.takenFromTableThisTurn = takenCard;
    this.tableCards[tableIndex] = this.drawFromDeck();
    this.log(`${p.name} picked ${getCardDisplayName(takenCard)} from market`);

    return { success: true, cardTaken: takenCard.id };
  }

  passTurn(playerId: number): { success: boolean; reason?: string } {
    if (this.isGameOver) {
      return { success: false, reason: 'Game over' };
    }
    const current = this.getCurrentPlayer();
    if (!current || current.id !== playerId) {
      return { success: false, reason: 'Not your turn' };
    }
    if (!this.takenFromTableThisTurn && this.pendingPenaltyType === 0) {
      return { success: false, reason: 'Must draw a card before passing' };
    }
    if (this.pendingPenaltyType !== 0) {
      return { success: false, reason: 'Must resolve penalty before passing' };
    }

    this.log(`${current.name} passed turn`);
    this.takenFromTableThisTurn = null;
    this.advanceTurn(1);
    return { success: true };
  }

  requestTrade(fromId: number, toId: number, cardId: string): { success: boolean; reason?: string } {
    if (!this.settings.enableBlindTrade) {
      return { success: false, reason: 'Blind Trade rule is disabled' };
    }
    if (this.isGameOver) {
      return { success: false, reason: 'Game over' };
    }
    const current = this.getCurrentPlayer();
    if (!current || current.id !== fromId) {
      return { success: false, reason: 'Not your turn' };
    }
    if (this.takenFromTableThisTurn || this.pendingPenaltyType !== 0) {
      return { success: false, reason: 'Cannot trade after drawing or under penalty' };
    }
    if (this.pendingTrade) {
      return { success: false, reason: 'Trade already pending' };
    }

    const rejectedList = this.rejectedTradesThisTurn[fromId] ?? [];
    if (rejectedList.includes(toId)) {
      return { success: false, reason: 'Target declined trade earlier this turn' };
    }

    const sender = this.findPlayer(fromId);
    const target = this.findPlayer(toId);
    if (!sender || !target) {
      return { success: false, reason: 'Player not found' };
    }
    if (target.finishedRank > 0) {
      return { success: false, reason: 'Target player already finished' };
    }

    const cardFrom = this.getCardById(fromId, cardId);
    if (!cardFrom) {
      return { success: false, reason: 'Card not found' };
    }
    if (cardFrom.isTradeLocked) {
      return { success: false, reason: 'Card is trade locked' };
    }

    const targetHasUnlocked = target.hand.some((c) => !c.isTradeLocked);
    if (!targetHasUnlocked) {
      return { success: false, reason: 'Target player has no tradeable cards' };
    }

    this.pendingTrade = {
      fromId,
      toId,
      cardFromId: cardId,
      status: 'PENDING',
    };
    this.log(`${sender.name} proposed a blind trade to ${target.name}`);
    return { success: true };
  }

  respondTrade(
    toId: number,
    accept: boolean,
    cardId = ''
  ): { success: boolean; reason?: string; accepted?: boolean } {
    if (!this.pendingTrade) {
      return { success: false, reason: 'No pending trade' };
    }
    if (this.pendingTrade.toId !== toId) {
      return { success: false, reason: 'Not the trade target' };
    }

    const { fromId, cardFromId } = this.pendingTrade;
    const sender = this.findPlayer(fromId);
    const target = this.findPlayer(toId);

    if (!accept) {
      if (!this.rejectedTradesThisTurn[fromId]) {
        this.rejectedTradesThisTurn[fromId] = [];
      }
      this.rejectedTradesThisTurn[fromId].push(toId);
      this.pendingTrade = null;
      if (sender && target) {
        this.log(`${target.name} declined ${sender.name}'s trade`);
      }
      return { success: true, accepted: false };
    }

    const cardFrom = this.getCardById(fromId, cardFromId);
    const cardTo = this.getCardById(toId, cardId);
    if (!sender || !target || !cardFrom || !cardTo) {
      this.pendingTrade = null;
      return { success: false, reason: 'Trade cards not found' };
    }
    if (cardFrom.isTradeLocked || cardTo.isTradeLocked) {
      this.pendingTrade = null;
      return { success: false, reason: 'One of the cards is trade locked' };
    }

    sender.hand = sender.hand.filter((c) => c.id !== cardFrom.id);
    target.hand = target.hand.filter((c) => c.id !== cardTo.id);

    cardFrom.isTradeLocked = true;
    cardTo.isTradeLocked = true;

    sender.hand.push(cardTo);
    target.hand.push(cardFrom);

    this.pendingTrade = null;
    this.log(`${sender.name} and ${target.name} completed a blind trade`);
    return { success: true, accepted: true };
  }

  callUno(playerId: number): { success: boolean; reason?: string } {
    const p = this.findPlayer(playerId);
    if (!p || p.finishedRank > 0) {
      return { success: false, reason: 'Invalid player' };
    }
    this.unoCalled[playerId] = true;
    this.log(`${p.name} called UNO!`);
    return { success: true };
  }

  private handlePlayerFinish(player: Player): void {
    const rank = this.finishedPlayers.length + 1;
    player.finishedRank = rank;
    this.finishedPlayers.push(player.id);
    this.log(`${player.name} finished #${rank}!`);

    const active = this.getActivePlayers();
    if (active.length <= 1) {
      if (active.length === 1) {
        const lastPlayer = active[0];
        lastPlayer.finishedRank = this.finishedPlayers.length + 1;
        this.finishedPlayers.push(lastPlayer.id);
      }
      this.isGameOver = true;
      this.log('Game over!');
    }
  }

  getResults(): PlayerResult[] {
    return this.finishedPlayers
      .map((pid) => this.findPlayer(pid))
      .filter((p): p is Player => p !== null)
      .map((p) => ({
        id: p.id,
        name: p.name,
        rank: p.finishedRank,
        isBot: p.isBot,
      }));
  }

  private advanceTurn(steps = 1): void {
    if (this.isGameOver) return;
    const active = this.getActivePlayers();
    if (active.length === 0) return;

    const currentP = this.getCurrentPlayer();
    if (currentP) {
      delete this.rejectedTradesThisTurn[currentP.id];
      delete this.unoCalled[currentP.id];
    }

    this.takenFromTableThisTurn = null;
    const totalPlayers = this.players.length;

    for (let s = 0; s < steps; s++) {
      for (let attempt = 0; attempt < totalPlayers; attempt++) {
        this.turnIndex = (this.turnIndex + this.direction) % totalPlayers;
        if (this.turnIndex < 0) {
          this.turnIndex += totalPlayers;
        }
        if (this.players[this.turnIndex].finishedRank === 0) {
          break;
        }
      }
    }
  }

  private refillTableCards(): void {
    if (!this.settings.enableOpenMarket) return;
    while (this.tableCards.length < 3) {
      this.tableCards.push(this.drawFromDeck());
    }
  }

  toClientState(viewerId: number): ClientGameState {
    return {
      settings: { ...this.settings },
      players: this.players.map((p) => ({
        id: p.id,
        name: p.name,
        handCount: p.hand.length,
        hand: p.id === viewerId ? p.hand.map((c) => ({ ...c })) : undefined,
        finishedRank: p.finishedRank,
        isBot: p.isBot,
      })),
      deckCount: this.deck.length,
      recentPlayedCards: this.playedCards.slice(-8).map((c) => ({ ...c })),
      currentCard: this.currentCard ? { ...this.currentCard } : null,
      tableCards: this.tableCards.map((c) => ({ ...c })),
      turnIndex: this.turnIndex,
      direction: this.direction,
      pendingPenaltyType: this.pendingPenaltyType,
      stackedPenaltyCount: this.stackedPenaltyCount,
      plusTwoTakenThisPenalty: this.plusTwoTakenThisPenalty,
      takenFromTableThisTurn: this.takenFromTableThisTurn ? { ...this.takenFromTableThisTurn } : null,
      pendingTrade: this.pendingTrade ? { ...this.pendingTrade } : null,
      rejectedTradesThisTurn: { ...this.rejectedTradesThisTurn },
      finishedPlayers: [...this.finishedPlayers],
      isGameOver: this.isGameOver,
      unoCalled: { ...this.unoCalled },
      actionLog: [...this.actionLog],
    };
  }

  getSnapshot(): GameStateSnapshot {
    return {
      settings: { ...this.settings },
      players: this.players.map((p) => ({
        ...p,
        hand: p.hand.map((c) => ({ ...c })),
      })),
      deckCount: this.deck.length,
      playedCards: this.playedCards.map((c) => ({ ...c })),
      currentCard: this.currentCard ? { ...this.currentCard } : null,
      tableCards: this.tableCards.map((c) => ({ ...c })),
      turnIndex: this.turnIndex,
      direction: this.direction,
      pendingPenaltyType: this.pendingPenaltyType,
      stackedPenaltyCount: this.stackedPenaltyCount,
      plusTwoTakenThisPenalty: this.plusTwoTakenThisPenalty,
      takenFromTableThisTurn: this.takenFromTableThisTurn ? { ...this.takenFromTableThisTurn } : null,
      pendingTrade: this.pendingTrade ? { ...this.pendingTrade } : null,
      rejectedTradesThisTurn: { ...this.rejectedTradesThisTurn },
      finishedPlayers: [...this.finishedPlayers],
      isGameOver: this.isGameOver,
      unoCalled: { ...this.unoCalled },
      actionLog: [...this.actionLog],
    };
  }
}
