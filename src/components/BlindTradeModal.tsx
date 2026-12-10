import React, { useState } from 'react';
import { ArrowLeftRight, X } from 'lucide-react';
import { Card } from '../shared/types';
import { UnoCard } from './UnoCard';

interface ProposeTradeModalProps {
  myHand: Card[];
  opponents: Array<{ id: number; name: string; handCount: number; finishedRank: number }>;
  rejectedIds: number[];
  onPropose: (toId: number, cardId: string) => void;
  onClose: () => void;
}

export const ProposeTradeModal: React.FC<ProposeTradeModalProps> = ({
  myHand,
  opponents,
  rejectedIds,
  onPropose,
  onClose,
}) => {
  const unlockedCards = myHand.filter((c) => !c.isTradeLocked);
  const eligibleOpponents = opponents.filter(
    (o) => o.finishedRank === 0 && o.handCount > 0 && !rejectedIds.includes(o.id)
  );

  const [selectedCardId, setSelectedCardId] = useState<string>(unlockedCards[0]?.id ?? '');
  const [selectedTargetId, setSelectedTargetId] = useState<number>(eligibleOpponents[0]?.id ?? 0);

  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-black/70 backdrop-blur-xs p-4"
      role="dialog"
      aria-modal="true"
    >
      <div className="w-full max-w-lg rounded-2xl bg-slate-900 border border-slate-700 p-6 shadow-2xl">
        <div className="flex items-center justify-between mb-4">
          <div className="flex items-center gap-2">
            <ArrowLeftRight className="w-5 h-5 text-amber-400" />
            <h2 className="text-lg font-bold text-white">Propose Blind Trade</h2>
          </div>
          <button
            type="button"
            onClick={onClose}
            className="p-1.5 rounded-lg text-slate-400 hover:text-white hover:bg-slate-800"
            aria-label="Close trade dialog"
          >
            <X className="w-5 h-5" />
          </button>
        </div>

        <p className="text-sm text-slate-300 mb-4">
          Offer one of your unlocked cards to another player. If they accept, you swap cards sight-unseen and both cards become trade-locked.
        </p>

        <div className="mb-5">
          <div className="text-xs font-medium text-slate-400 mb-2">1. Select Opponent</div>
          {eligibleOpponents.length === 0 ? (
            <div className="text-sm text-amber-300 bg-amber-950/40 border border-amber-800/60 rounded-xl p-3">
              No eligible opponents available for a trade this turn.
            </div>
          ) : (
            <div className="flex flex-wrap gap-2">
              {eligibleOpponents.map((opp) => (
                <button
                  key={opp.id}
                  type="button"
                  onClick={() => setSelectedTargetId(opp.id)}
                  className={`px-3.5 py-2 rounded-xl text-sm font-medium border transition-colors whitespace-nowrap ${
                    selectedTargetId === opp.id
                      ? 'bg-emerald-600 border-emerald-400 text-white'
                      : 'bg-slate-800 border-slate-700 text-slate-300 hover:bg-slate-700'
                  }`}
                >
                  {opp.name} ({opp.handCount} cards)
                </button>
              ))}
            </div>
          )}
        </div>

        <div className="mb-6">
          <div className="text-xs font-medium text-slate-400 mb-2">2. Choose Card to Offer</div>
          {unlockedCards.length === 0 ? (
            <div className="text-sm text-amber-300 bg-amber-950/40 border border-amber-800/60 rounded-xl p-3">
              All cards in your hand are trade-locked.
            </div>
          ) : (
            <div className="flex gap-2.5 overflow-x-auto py-3 px-1">
              {unlockedCards.map((c) => (
                <UnoCard
                  key={c.id}
                  card={c}
                  size="sm"
                  selected={selectedCardId === c.id}
                  onClick={() => setSelectedCardId(c.id)}
                />
              ))}
            </div>
          )}
        </div>

        <div className="flex justify-end gap-3">
          <button
            type="button"
            onClick={onClose}
            className="px-4 py-2 rounded-xl text-sm font-medium text-slate-300 bg-slate-800 hover:bg-slate-700"
          >
            Cancel
          </button>
          <button
            type="button"
            disabled={!selectedCardId || !selectedTargetId}
            onClick={() => onPropose(selectedTargetId, selectedCardId)}
            className="px-5 py-2 rounded-xl text-sm font-semibold text-white bg-amber-600 hover:bg-amber-500 disabled:opacity-40 disabled:cursor-not-allowed"
          >
            Send Offer
          </button>
        </div>
      </div>
    </div>
  );
};

interface IncomingTradeModalProps {
  fromName: string;
  myHand: Card[];
  onRespond: (accept: boolean, cardId?: string) => void;
}

export const IncomingTradeModal: React.FC<IncomingTradeModalProps> = ({
  fromName,
  myHand,
  onRespond,
}) => {
  const unlockedCards = myHand.filter((c) => !c.isTradeLocked);
  const [selectedCardId, setSelectedCardId] = useState<string>(unlockedCards[0]?.id ?? '');

  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-black/75 backdrop-blur-xs p-4"
      role="dialog"
      aria-modal="true"
    >
      <div className="w-full max-w-lg rounded-2xl bg-slate-900 border border-amber-500/40 p-6 shadow-2xl">
        <div className="flex items-center gap-2 mb-2">
          <ArrowLeftRight className="w-5 h-5 text-amber-400" />
          <h2 className="text-lg font-bold text-white">Incoming Blind Trade</h2>
        </div>
        <p className="text-sm text-slate-300 mb-4">
          <strong className="text-white">{fromName}</strong> wants to swap a hidden card with you. Pick a card to trade back or decline.
        </p>

        <div className="flex gap-2.5 overflow-x-auto py-3 px-1 mb-5">
          {unlockedCards.map((c) => (
            <UnoCard
              key={c.id}
              card={c}
              size="sm"
              selected={selectedCardId === c.id}
              onClick={() => setSelectedCardId(c.id)}
            />
          ))}
        </div>

        <div className="flex justify-end gap-3">
          <button
            type="button"
            onClick={() => onRespond(false)}
            className="px-4 py-2 rounded-xl text-sm font-medium text-slate-200 bg-slate-800 hover:bg-slate-700"
          >
            Decline
          </button>
          <button
            type="button"
            disabled={!selectedCardId}
            onClick={() => onRespond(true, selectedCardId)}
            className="px-5 py-2 rounded-xl text-sm font-semibold text-white bg-emerald-600 hover:bg-emerald-500 disabled:opacity-40"
          >
            Accept & Swap
          </button>
        </div>
      </div>
    </div>
  );
};
