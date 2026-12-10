import React from 'react';
import { Ban, Lock, RefreshCw } from 'lucide-react';
import { Card, CardColor, COLOR_LABELS, getCardWeightLabel } from '../shared/types';

interface UnoCardProps {
  card: Card;
  size?: 'xs' | 'sm' | 'md' | 'lg';
  playable?: boolean;
  dimmed?: boolean;
  selected?: boolean;
  onClick?: () => void;
  title?: string;
}

const COLOR_STYLES: Record<CardColor, { bg: string; border: string; text: string }> = {
  0: { bg: 'bg-zinc-900', border: 'border-zinc-700', text: 'text-zinc-900' },
  1: { bg: 'bg-red-600', border: 'border-red-500', text: 'text-red-700' },
  2: { bg: 'bg-blue-600', border: 'border-blue-500', text: 'text-blue-700' },
  3: { bg: 'bg-emerald-600', border: 'border-emerald-500', text: 'text-emerald-700' },
  4: { bg: 'bg-amber-500', border: 'border-amber-400', text: 'text-amber-700' },
};

const SIZE_CLASSES = {
  xs: 'w-12 h-[4.5rem] rounded-lg p-1',
  sm: 'w-16 h-24 rounded-xl p-1',
  md: 'w-[5.5rem] h-[8.25rem] sm:w-24 sm:h-36 rounded-xl p-1.5',
  lg: 'w-28 h-42 sm:w-32 sm:h-48 rounded-2xl p-2',
};

export const UnoCard: React.FC<UnoCardProps> = ({
  card,
  size = 'md',
  playable = false,
  dimmed = false,
  selected = false,
  onClick,
  title,
}) => {
  const palette = COLOR_STYLES[card.clr] ?? COLOR_STYLES[0];
  const label = getCardWeightLabel(card.weight);
  const colorName = COLOR_LABELS[card.clr] ?? 'Wild';
  const cornerText =
    card.weight === 10
      ? 'REV'
      : card.weight === 11
      ? 'BLK'
      : card.weight === 12
      ? 'WLD'
      : label;

  const isInteractive = Boolean(onClick);

  const renderCenter = () => {
    if (card.weight === 10) {
      return <RefreshCw className={size === 'xs' ? 'w-4 h-4' : size === 'sm' ? 'w-6 h-6' : 'w-8 h-8'} strokeWidth={2.5} />;
    }
    if (card.weight === 11) {
      return <Ban className={size === 'xs' ? 'w-4 h-4' : size === 'sm' ? 'w-6 h-6' : 'w-8 h-8'} strokeWidth={2.5} />;
    }
    if (card.weight === 12) {
      return (
        <div className="grid grid-cols-2 w-7 h-7 sm:w-9 sm:h-9 rounded-full overflow-hidden border-2 border-white shadow-sm">
          <div className="bg-red-500" />
          <div className="bg-blue-500" />
          <div className="bg-amber-400" />
          <div className="bg-emerald-500" />
        </div>
      );
    }
    if (card.weight === 14) {
      return (
        <div className="flex flex-col items-center leading-none">
          <span className={size === 'lg' ? 'text-2xl font-extrabold' : 'text-lg sm:text-xl font-extrabold'}>+4</span>
        </div>
      );
    }
    return (
      <span
        className={`font-display font-extrabold tracking-tight leading-none ${
          size === 'xs'
            ? 'text-base'
            : size === 'sm'
            ? 'text-xl'
            : size === 'lg'
            ? 'text-4xl'
            : 'text-2xl sm:text-3xl'
        }`}
      >
        {label}
      </span>
    );
  };

  const Tag = isInteractive ? 'button' : 'div';

  return (
    <Tag
      type={isInteractive ? 'button' : undefined}
      onClick={onClick}
      aria-label={`${colorName} ${label}`}
      title={title ?? `${colorName} ${label}`}
      className={`relative select-none bg-white shadow-md transition-transform duration-150 ease-out shrink-0 ${
        SIZE_CLASSES[size]
      } ${
        isInteractive
          ? 'cursor-pointer focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-white focus-visible:ring-offset-2 focus-visible:ring-offset-emerald-950'
          : ''
      } ${
        playable
          ? 'hover:-translate-y-2.5 ring-2 ring-emerald-300 shadow-lg'
          : isInteractive && !dimmed
          ? 'hover:-translate-y-1'
          : ''
      } ${selected ? '-translate-y-3 ring-3 ring-amber-300' : ''} ${
        dimmed ? 'opacity-50 hover:opacity-75' : 'opacity-100'
      }`}
    >
      <div
        className={`relative w-full h-full rounded-[inherit] ${palette.bg} flex flex-col justify-between overflow-hidden p-1.5 text-white`}
      >
        {/* Top-left corner index */}
        <div className="flex items-center justify-between leading-none">
          <span
            className={`font-mono font-bold tabular-nums drop-shadow-sm ${
              size === 'xs' ? 'text-[9px]' : size === 'sm' ? 'text-[10px]' : 'text-xs'
            }`}
          >
            {cornerText}
          </span>
          {card.isTradeLocked && size !== 'xs' && (
            <span className="inline-flex items-center gap-0.5 text-[10px] font-medium text-white/90" title="Trade Locked">
              <Lock className="w-2.5 h-2.5" />
            </span>
          )}
        </div>

        {/* Center motif */}
        <div className="flex items-center justify-center my-auto">
          <div
            className={`flex items-center justify-center rounded-full bg-white/95 ${palette.text} shadow-inner ${
              size === 'xs'
                ? 'w-7 h-7'
                : size === 'sm'
                ? 'w-10 h-10'
                : size === 'lg'
                ? 'w-16 h-20 -rotate-12'
                : 'w-12 h-14 sm:w-13 sm:h-16 -rotate-12'
            }`}
          >
            <div className={size === 'lg' || size === 'md' ? 'rotate-12 flex items-center justify-center' : 'flex items-center justify-center'}>
              {renderCenter()}
            </div>
          </div>
        </div>

        {/* Bottom-right corner index */}
        <div className="flex items-center justify-between leading-none">
          {size !== 'xs' && (
            <span className="text-[9px] font-medium text-white/80 tracking-tight truncate">
              {colorName}
            </span>
          )}
          <span
            className={`font-mono font-bold tabular-nums rotate-180 drop-shadow-sm ml-auto ${
              size === 'xs' ? 'text-[9px]' : size === 'sm' ? 'text-[10px]' : 'text-xs'
            }`}
          >
            {cornerText}
          </span>
        </div>
      </div>
    </Tag>
  );
};
