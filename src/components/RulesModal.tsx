import React from 'react';
import { X } from 'lucide-react';

interface RulesModalProps {
  onClose: () => void;
}

export const RulesModal: React.FC<RulesModalProps> = ({ onClose }) => {
  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-black/70 backdrop-blur-xs p-4"
      role="dialog"
      aria-modal="true"
      aria-labelledby="rules-modal-title"
    >
      <div className="w-full max-w-xl rounded-2xl bg-slate-900 border border-slate-700 p-6 shadow-2xl max-h-[85vh] overflow-y-auto">
        <div className="flex items-center justify-between mb-4">
          <h2 id="rules-modal-title" className="text-xl font-bold text-white">
            How to Play Uno_Undete
          </h2>
          <button
            type="button"
            onClick={onClose}
            className="p-2 rounded-lg text-slate-400 hover:text-white hover:bg-slate-800"
            aria-label="Close rules"
          >
            <X className="w-5 h-5" />
          </button>
        </div>

        <div className="space-y-4 text-sm text-slate-300 leading-relaxed">
          <div>
            <h3 className="font-semibold text-white mb-1">1. Open Market Drawing</h3>
            <p>
              Instead of drawing blind, 3 face-up cards sit in the Open Market. When you pick a card from the market, you may immediately play that exact card if it matches, or click <strong className="text-white">Pass Turn</strong> to keep it.
            </p>
          </div>

          <div>
            <h3 className="font-semibold text-white mb-1">2. Special Action Cards</h3>
            <ul className="list-disc pl-5 space-y-1">
              <li><strong className="text-white">Reverse:</strong> Flips turn direction (acts as Skip in 1v1 matches).</li>
              <li><strong className="text-white">Block:</strong> Skips the next active player.</li>
              <li><strong className="text-white">+2 / +4:</strong> Forces the next player to draw cards from the market (or stack another +2 / +4 when stacking is enabled).</li>
              <li><strong className="text-white">Wild & Wild +4:</strong> Choose the next active color.</li>
            </ul>
          </div>

          <div>
            <h3 className="font-semibold text-white mb-1">3. Calling UNO!</h3>
            <p>
              When you have 2 cards left and are about to play down to 1 card, press <strong className="text-amber-300">Uno!</strong> first. Playing down to 1 card without calling UNO incurs a +2 card penalty.
            </p>
          </div>

          <div>
            <h3 className="font-semibold text-white mb-1">4. Room Modifiers</h3>
            <ul className="list-disc pl-5 space-y-1">
              <li><strong className="text-white">Stacking:</strong> Chain +2 on +2 and +4 on +4 to pass a combined penalty.</li>
              <li><strong className="text-white">Instant Market Refill:</strong> Refills market slots immediately after each +2 penalty pick.</li>
              <li><strong className="text-white">Blind Trade:</strong> Swap one hidden card with an opponent before drawing. Traded cards become trade-locked.</li>
            </ul>
          </div>
        </div>

        <div className="mt-6 flex justify-end">
          <button
            type="button"
            onClick={onClose}
            className="px-5 py-2 rounded-xl text-sm font-semibold text-white bg-emerald-600 hover:bg-emerald-500"
          >
            Got It
          </button>
        </div>
      </div>
    </div>
  );
};
