import React from 'react';
import { CardColor } from '../shared/types';

interface ColorPickerModalProps {
  onSelectColor: (color: CardColor) => void;
  onCancel?: () => void;
}

const COLORS: Array<{ clr: CardColor; label: string; bg: string; hover: string }> = [
  { clr: 1, label: 'Red', bg: 'bg-red-600', hover: 'hover:bg-red-500' },
  { clr: 2, label: 'Blue', bg: 'bg-blue-600', hover: 'hover:bg-blue-500' },
  { clr: 3, label: 'Green', bg: 'bg-emerald-600', hover: 'hover:bg-emerald-500' },
  { clr: 4, label: 'Yellow', bg: 'bg-amber-500', hover: 'hover:bg-amber-400' },
];

export const ColorPickerModal: React.FC<ColorPickerModalProps> = ({ onSelectColor, onCancel }) => {
  return (
    <div
      className="fixed inset-0 z-50 flex items-center justify-center bg-black/70 backdrop-blur-xs p-4"
      role="dialog"
      aria-modal="true"
      aria-labelledby="wild-color-title"
    >
      <div className="w-full max-w-sm rounded-2xl bg-slate-900 border border-slate-700/80 p-6 shadow-2xl">
        <h2 id="wild-color-title" className="text-xl font-bold text-white text-center mb-1">
          Choose Active Color
        </h2>
        <p className="text-sm text-slate-400 text-center mb-5">
          Select the color that continues play after your Wild card.
        </p>

        <div className="grid grid-cols-2 gap-3">
          {COLORS.map((item) => (
            <button
              key={item.clr}
              type="button"
              onClick={() => onSelectColor(item.clr)}
              className={`${item.bg} ${item.hover} min-h-[56px] rounded-xl text-white font-semibold text-base shadow-md transition-transform active:scale-95 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-white`}
            >
              {item.label}
            </button>
          ))}
        </div>

        {onCancel && (
          <button
            type="button"
            onClick={onCancel}
            className="mt-4 w-full py-2.5 px-4 rounded-xl text-sm font-medium text-slate-300 bg-slate-800 hover:bg-slate-700 transition-colors"
          >
            Cancel
          </button>
        )}
      </div>
    </div>
  );
};
