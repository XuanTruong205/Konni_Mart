import { useEffect, useId, useMemo, useRef, useState } from 'react';
import { ArrowRight, MagnifyingGlass, X } from '@phosphor-icons/react';
import { Image, money } from './components';
import { api } from './services/api';
import type { Product } from './types';

const normalize = (s: string) =>
  s
    .trim()
    .toLowerCase()
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .replace(/đ/g, 'd');

export default function SearchBox({
  value,
  onChange,
  products,
  branchId,
  onSearch,
  onProduct,
  loading,
}: {
  value: string;
  onChange: (value: string) => void;
  products: Product[];
  branchId?: string;
  onSearch: () => void;
  onProduct: (p: Product) => void;
  loading: boolean;
}) {
  const [open, setOpen] = useState(false);
  const [query, setQuery] = useState(value);
  const [active, setActive] = useState(-1);
  const [remoteSuggestions, setRemoteSuggestions] = useState<Product[] | null>(null);
  const [remoteLoading, setRemoteLoading] = useState(false);
  const root = useRef<HTMLDivElement>(null);
  const input = useRef<HTMLInputElement>(null);
  const seqRef = useRef(0);
  const id = useId();

  useEffect(() => {
    const timer = setTimeout(() => {
      setQuery(value);
      setActive(-1);
    }, 200);
    return () => clearTimeout(timer);
  }, [value]);

  // Live API suggestion with AbortController + sequence guard (Scenario A04: ignore stale responses)
  useEffect(() => {
    const trimmed = query.trim();
    if (!api.isLiveMode() || !trimmed) {
      setRemoteSuggestions(null);
      setRemoteLoading(false);
      return;
    }
    const seq = ++seqRef.current;
    const controller = new AbortController();
    setRemoteLoading(true);
    api
      .suggestProducts(trimmed, branchId, controller.signal)
      .then((items) => {
        if (seq === seqRef.current) {
          setRemoteSuggestions(items);
          setRemoteLoading(false);
        }
      })
      .catch((err) => {
        if (err instanceof DOMException && err.name === 'AbortError') return;
        if (seq === seqRef.current) {
          // Fallback cleanly to local catalog matches if server suggest is unreachable
          setRemoteSuggestions(null);
          setRemoteLoading(false);
        }
      });
    return () => controller.abort();
  }, [query, branchId]);

  useEffect(() => {
    const close = (e: PointerEvent) => {
      if (e.target instanceof Node && !root.current?.contains(e.target)) setOpen(false);
    };
    const navigate = () => setOpen(false);
    document.addEventListener('pointerdown', close);
    window.addEventListener('hashchange', navigate);
    return () => {
      document.removeEventListener('pointerdown', close);
      window.removeEventListener('hashchange', navigate);
    };
  }, []);

  const localMatches = useMemo(() => {
    const term = normalize(query);
    return products.filter((p) => p.active !== false && (!term || normalize(`${p.name} ${p.origin}`).includes(term)));
  }, [products, query]);

  const suggestions = (remoteSuggestions ?? localMatches).slice(0, 5);
  const totalMatchCount = remoteSuggestions ? Math.max(remoteSuggestions.length, localMatches.length) : localMatches.length;
  const searching = query !== value || remoteLoading;
  const showResults = () => {
    setOpen(false);
    setActive(-1);
    onSearch();
  };
  const choose = (p: Product) => {
    setOpen(false);
    setActive(-1);
    input.current?.blur();
    onProduct(p);
  };

  useEffect(() => {
    if (active >= 0) document.getElementById(`${id}-${active}`)?.scrollIntoView({ block: 'nearest' });
  }, [active, id]);

  return (
    <div
      className="search-box"
      ref={root}
      onBlur={(e) => {
        if (!e.currentTarget.contains(e.relatedTarget as Node | null)) setOpen(false);
      }}
    >
      <form
        className="search"
        role="search"
        onSubmit={(e) => {
          e.preventDefault();
          showResults();
        }}
      >
        <MagnifyingGlass size={20} />
        <input
          ref={input}
          role="combobox"
          aria-label="Tìm sản phẩm"
          aria-autocomplete="list"
          aria-expanded={open}
          aria-controls={open ? id : undefined}
          aria-activedescendant={open && active >= 0 ? `${id}-${active}` : undefined}
          autoComplete="off"
          placeholder="Hôm nay bạn muốn ăn gì?"
          value={value}
          onFocus={() => setOpen(true)}
          onChange={(e) => {
            onChange(e.target.value);
            setOpen(true);
            setActive(-1);
          }}
          onKeyDown={(e) => {
            if (e.nativeEvent.isComposing) return;
            if (e.key === 'Escape') {
              e.preventDefault();
              setOpen(false);
              setActive(-1);
            }
            if (e.key === 'ArrowDown') {
              e.preventDefault();
              setOpen(true);
              if (suggestions.length) setActive((i) => Math.min(i + 1, suggestions.length - 1));
            }
            if (e.key === 'ArrowUp') {
              e.preventDefault();
              if (suggestions.length) setActive((i) => Math.max(i - 1, 0));
            }
            if (e.key === 'Enter' && open && active >= 0 && suggestions[active] && !searching) {
              e.preventDefault();
              choose(suggestions[active]);
            }
          }}
        />
        {value && (
          <button
            type="button"
            aria-label="Xóa tìm kiếm"
            onClick={() => {
              onChange('');
              setQuery('');
              setActive(-1);
              input.current?.focus();
              setOpen(true);
            }}
          >
            <X size={16} />
          </button>
        )}
        <button type="submit" className="search-submit" aria-label="Tìm kiếm">
          <ArrowRight size={20} />
        </button>
      </form>
      {open && (
        <div className="search-dropdown">
          <div className="search-dropdown-heading">
            <strong>{value.trim() ? 'Sản phẩm phù hợp' : 'Gợi ý cho bạn'}</strong>
            <button type="button" aria-label="Đóng gợi ý tìm kiếm" onClick={() => setOpen(false)}>
              <X size={17} />
            </button>
          </div>
          <div className="search-suggestions" role="listbox" id={id} aria-label="Sản phẩm gợi ý" aria-busy={loading || searching}>
            {loading || searching ? (
              <p className="search-message" role="status">
                Đang tìm sản phẩm…
              </p>
            ) : suggestions.length ? (
              suggestions.map((p, i) => (
                <div
                  key={p.id}
                  id={`${id}-${i}`}
                  role="option"
                  aria-selected={active === i}
                  className={`search-suggestion ${active === i ? 'active' : ''}`}
                  onPointerMove={() => setActive(i)}
                  onPointerDown={(e) => e.preventDefault()}
                  onClick={() => choose(p)}
                >
                  <Image src={p.image} alt={p.name} />
                  <span>
                    <strong>{p.name}</strong>
                    <small>
                      {p.unit}
                      {p.origin ? ` · ${p.origin}` : ''}
                      {!p.stock && ' · Hết hàng'}
                    </small>
                  </span>
                  <b>{money(p.price)}</b>
                </div>
              ))
            ) : (
              <p className="search-message">Chưa tìm thấy sản phẩm cho “{query}”. Thử tên khác hoặc xóa tìm kiếm.</p>
            )}
          </div>
          {!loading && !searching && suggestions.length > 0 && (
            <button type="button" className="search-see-all" onClick={showResults}>
              {value.trim() ? `Xem tất cả ${totalMatchCount} kết quả` : 'Xem tất cả sản phẩm'}
              <ArrowRight size={16} />
            </button>
          )}
        </div>
      )}
    </div>
  );
}
