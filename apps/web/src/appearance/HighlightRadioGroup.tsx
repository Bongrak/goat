// One radio group for the highlight theme cards and the color choices: roving focus, arrow keys, Home/End.
import type { KeyboardEvent, ReactNode } from "react";
import { cn } from "../lib/utils";
import { isImeComposingEvent } from "../ui-state/ime.ts";

export function HighlightRadioGroup<T extends string>({
  options,
  value,
  disabled,
  label,
  onSelect,
  className,
  optionClassName,
  children,
}: {
  options: readonly T[];
  value: T;
  disabled: boolean;
  label: string;
  onSelect: (option: T) => void;
  className: string;
  optionClassName: string;
  children: (option: T) => ReactNode;
}) {
  const onKeyDown = (event: KeyboardEvent<HTMLDivElement>) => {
    if (disabled || isImeComposingEvent(event)) return;
    const radios = Array.from(
      event.currentTarget.querySelectorAll<HTMLButtonElement>('button[role="radio"]'),
    );
    const current = radios.indexOf(event.target as HTMLButtonElement);
    if (current < 0) return;
    const next = {
      ArrowRight: (current + 1) % radios.length,
      ArrowDown: (current + 1) % radios.length,
      ArrowLeft: (current - 1 + radios.length) % radios.length,
      ArrowUp: (current - 1 + radios.length) % radios.length,
      Home: 0,
      End: radios.length - 1,
      " ": current,
      Enter: current,
    }[event.key];
    const option = next === undefined ? undefined : options[next];
    if (next === undefined || option === undefined) return;
    event.preventDefault();
    radios[next]?.focus();
    onSelect(option);
  };

  return (
    <div
      role="radiogroup"
      aria-label={label}
      aria-disabled={disabled || undefined}
      onKeyDown={onKeyDown}
      className={className}
    >
      {options.map((option) => {
        const selected = value === option;
        return (
          <button
            key={option}
            type="button"
            role="radio"
            disabled={disabled}
            aria-checked={selected}
            tabIndex={!disabled && selected ? 0 : -1}
            data-answer-highlight-option={option}
            onClick={() => onSelect(option)}
            className={cn(
              "flex min-w-0 flex-col rounded-lg border transition-colors outline-none focus-visible:ring-2 focus-visible:ring-ring",
              disabled
                ? "cursor-not-allowed border-border/70 bg-card/50 opacity-45"
                : selected
                  ? "border-ring bg-accent/60 shadow-xs"
                  : "cursor-pointer border-border bg-card hover:bg-accent/40",
              optionClassName,
            )}
          >
            {children(option)}
          </button>
        );
      })}
    </div>
  );
}
