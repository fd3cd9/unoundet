export type CardColor = 0 | 1 | 2 | 3 | 4; // 0: Wild, 1: Red, 2: Blue, 3: Green, 4: Yellow

export interface Card {
  id: string;
  clr: CardColor;
  weight: number; // 0-9: numbers, 10: Reverse, 11: Block, 12: Wild, 13: +2, 14: +4
  isTradeLocked: boolean;
}

export interface RoomSettings {
  enableOpenMarket: boolean;
  instantMarketRefill: boolean;
  enableBlindTrade: boolean;
  enableStacking: boolean;
}

export interface Player {
  id: number;
  name: string;
  hand: Card[];
  finishedRank: number;
  isBot: boolean;
}

export interface PendingTrade {
  fromId: number;
  toId: number;
  cardFromId: string;
  status: 'PENDING';
}

export interface GameLogEntry {
  id: string;
  text: string;
  timestamp: number;
}

export interface PlayerResult {
  id: number;
  name: string;
  rank: number;
  isBot: boolean;
}

export interface GameStateSnapshot {
  settings: RoomSettings;
  players: Player[];
  deckCount: number;
  playedCards: Card[];
  currentCard: Card | null;
  tableCards: Card[];
  turnIndex: number;
  direction: 1 | -1;
  pendingPenaltyType: 0 | 13 | 14;
  stackedPenaltyCount: number;
  plusTwoTakenThisPenalty: number;
  takenFromTableThisTurn: Card | null;
  pendingTrade: PendingTrade | null;
  rejectedTradesThisTurn: Record<number, number[]>;
  finishedPlayers: number[];
  isGameOver: boolean;
  unoCalled: Record<number, boolean>;
  actionLog: GameLogEntry[];
}

export interface ClientGameState {
  settings: RoomSettings;
  players: Array<{
    id: number;
    name: string;
    handCount: number;
    hand?: Card[]; // only present for the viewing player
    finishedRank: number;
    isBot: boolean;
  }>;
  deckCount: number;
  recentPlayedCards: Card[];
  currentCard: Card | null;
  tableCards: Card[];
  turnIndex: number;
  direction: 1 | -1;
  pendingPenaltyType: 0 | 13 | 14;
  stackedPenaltyCount: number;
  plusTwoTakenThisPenalty: number;
  takenFromTableThisTurn: Card | null;
  pendingTrade: PendingTrade | null;
  rejectedTradesThisTurn: Record<number, number[]>;
  finishedPlayers: number[];
  isGameOver: boolean;
  unoCalled: Record<number, boolean>;
  actionLog: GameLogEntry[];
}

export const COLOR_LABELS: Record<CardColor, string> = {
  0: 'Wild',
  1: 'Red',
  2: 'Blue',
  3: 'Green',
  4: 'Yellow',
};

export function getCardWeightLabel(weight: number): string {
  if (weight >= 0 && weight <= 9) return String(weight);
  switch (weight) {
    case 10:
      return 'Reverse';
    case 11:
      return 'Block';
    case 12:
      return 'Wild';
    case 13:
      return '+2';
    case 14:
      return '+4';
    default:
      return '?';
  }
}

export function getCardDisplayName(card: Card): string {
  const color = COLOR_LABELS[card.clr] ?? 'Wild';
  const weight = getCardWeightLabel(card.weight);
  if (card.clr === 0) return weight;
  return `${color} ${weight}`;
}

export function defaultRoomSettings(): RoomSettings {
  return {
    enableOpenMarket: true,
    instantMarketRefill: false,
    enableBlindTrade: false,
    enableStacking: true,
  };
}
