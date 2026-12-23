import { useId, useRef, useState, type KeyboardEvent } from 'react';
import { t } from '@/services/i18n';
import type { Person } from '@/types/api';

/** A character identifier pasted by hand, the only way to assign someone who is not connected. */
const IDENTIFIER = /^(?=.*\d)(?=.*[a-z:])[a-z0-9:_-]{5,64}$/i;

interface PersonPickerProps {
  label: string;
  /** Identifier of the chosen character, empty when nobody is chosen. */
  value: string;
  /** Stored name, shown when the character is not connected. */
  name: string;
  people: Person[];
  onOpen: () => void;
  onPick: (person: { identifier: string; name: string }) => void;
}

function matches(person: Person, term: string): boolean {
  return term === '' || person.name.toLowerCase().includes(term) || String(person.src) === term;
}

/** Choose a person by name or server ID. Nobody has to know or type a character identifier. */
export function PersonPicker({ label, value, name, people, onOpen, onPick }: PersonPickerProps) {
  const id = useId();
  const [query, setQuery] = useState('');
  const [open, setOpen] = useState(false);
  const [active, setActive] = useState(0);
  const [changing, setChanging] = useState(false);
  const [pasted, setPasted] = useState(false);
  const list = useRef<HTMLUListElement>(null);

  const online = people.find((person) => person.identifier === value);
  const term = query.trim().toLowerCase();
  const options = people.filter((person) => matches(person, term));
  const offer = options.length === 0 && IDENTIFIER.test(query.trim()) ? query.trim() : '';
  const count = options.length + (offer ? 1 : 0);

  const close = () => {
    setOpen(false);
    setChanging(false);
    setQuery('');
    setActive(0);
  };

  const choose = (index: number) => {
    const person = options[index];
    if (!person && !offer) return;
    setPasted(!person);
    onPick(person ? { identifier: person.identifier, name: person.name } : { identifier: offer, name: '' });
    close();
  };

  const move = (step: number) => {
    if (count === 0) return;
    const next = (active + step + count) % count;
    setActive(next);
    list.current?.children[next]?.scrollIntoView({ block: 'nearest' });
  };

  const onKeyDown = (event: KeyboardEvent<HTMLInputElement>) => {
    if (event.key === 'ArrowDown' || event.key === 'ArrowUp') {
      event.preventDefault();
      setOpen(true);
      move(event.key === 'ArrowDown' ? 1 : -1);
    } else if (event.key === 'Enter' && open) {
      event.preventDefault();
      choose(active);
    } else if (event.key === 'Escape' && (open || changing)) {
      // Escape closes the list only; without this it would close the whole tablet.
      event.stopPropagation();
      close();
    }
  };

  if (value && !changing) {
    return (
      <div className="ns-field">
        <span id={`${id}-label`}>{label}</span>
        <div className="vx-person" role="group" aria-labelledby={`${id}-label`}>
          <span className="vx-person-name">{online?.name || name || value}</span>
          {online && <span className="ns-meta">{t('ui.person_id', { id: online.src })}</span>}
          <button type="button" className="ns-button ns-button-sm" onClick={() => { setChanging(true); setPasted(false); }}>{t('ui.change')}</button>
        </div>
        {pasted && !online && (
          <input className="ns-input" type="text" maxLength={100} value={name} placeholder={t('ui.person_name')} aria-label={t('ui.person_name')} onChange={(event) => onPick({ identifier: value, name: event.target.value })} />
        )}
      </div>
    );
  }

  return (
    <div className="ns-field vx-picker">
      <label htmlFor={id}>{label}</label>
      <input
        id={id}
        className="ns-input"
        type="text"
        role="combobox"
        aria-expanded={open}
        aria-controls={`${id}-list`}
        aria-activedescendant={open && count > 0 ? `${id}-${active}` : undefined}
        autoComplete="off"
        spellCheck={false}
        autoFocus={changing}
        value={query}
        placeholder={t('ui.person_search')}
        onFocus={() => { setOpen(true); onOpen(); }}
        onClick={() => setOpen(true)}
        onBlur={close}
        onChange={(event) => { setQuery(event.target.value); setActive(0); setOpen(true); }}
        onKeyDown={onKeyDown}
      />
      {open && (
        // Pressing on the list must not blur the input before the click lands.
        <ul id={`${id}-list`} ref={list} className="vx-picker-list" role="listbox" aria-label={label} onMouseDown={(event) => event.preventDefault()}>
          {options.map((person, index) => (
            <li key={person.identifier} id={`${id}-${index}`} role="option" aria-selected={index === active} onClick={() => choose(index)}>
              <span>{person.name}</span>
              <span className="ns-meta">{t('ui.person_id', { id: person.src })}</span>
            </li>
          ))}
          {offer && <li id={`${id}-0`} role="option" aria-selected onClick={() => choose(0)}>{t('ui.person_use_id', { value: offer })}</li>}
          {count === 0 && <li className="vx-muted" role="presentation">{t('ui.person_none')}</li>}
        </ul>
      )}
    </div>
  );
}
