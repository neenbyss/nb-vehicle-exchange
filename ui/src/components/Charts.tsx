import { t } from '@/services/i18n';
import { dayLabel, compactMoney } from '@/lib/format';
import type { StatsSeriesPoint } from '@/types/api';

interface BarChartProps {
  series: StatsSeriesPoint[];
  kind: 'sales' | 'revenue' | 'margin';
}

/** Column chart driven by real series data. Neutral columns with one accent on the latest period. */
export function BarChart({ series, kind }: BarChartProps) {
  const data = series.slice(-14);
  const values = data.map((point) => (kind === 'sales' ? point.sales : kind === 'revenue' ? point.revenue : point.margin));
  const max = Math.max(1, ...values);
  const width = 560;
  const height = 180;
  const left = 48;
  const right = 8;
  const top = 8;
  const bottom = 24;
  const plotW = width - left - right;
  const plotH = height - top - bottom;
  const slot = data.length > 0 ? plotW / data.length : plotW;
  const barWidth = Math.max(4, Math.min(20, slot * 0.5));
  const ticks = [0, 0.5, 1];

  if (data.length === 0) {
    return <p className="vx-muted">{t('stats.no_data')}</p>;
  }

  return (
    <svg className="vx-chart" viewBox={`0 0 ${width} ${height}`} role="img" aria-label={t(`stats.chart.${kind}`)}>
      {ticks.map((ratio) => {
        const y = top + plotH - ratio * plotH;
        const label = ratio === 0 ? '0' : kind === 'sales' ? String(Math.round(max * ratio)) : compactMoney(max * ratio);
        return (
          <g key={ratio}>
            <line className="vx-chart-grid" x1={left} x2={width - right} y1={y} y2={y} />
            <text x={left - 8} y={y + 3} textAnchor="end">{label}</text>
          </g>
        );
      })}
      {data.map((point, index) => {
        const value = Math.max(0, values[index]);
        const barHeight = Math.max(2, (value / max) * plotH);
        const x = left + index * slot + (slot - barWidth) / 2;
        const latest = index === data.length - 1;
        return (
          <g key={point.date}>
            <rect x={x} y={top + plotH - barHeight} width={barWidth} height={barHeight} rx={2} data-latest={latest ? 'true' : undefined} />
            {(data.length <= 8 || index % 2 === 0 || latest) && (
              <text x={x + barWidth / 2} y={height - 8} textAnchor="middle">
                {dayLabel(point.date)}
              </text>
            )}
          </g>
        );
      })}
    </svg>
  );
}

interface BarRowsProps {
  rows: { key: string; label: string; value: number; display: string }[];
}

export function BarRows({ rows }: BarRowsProps) {
  const max = Math.max(1, ...rows.map((row) => row.value));
  return (
    <div className="vx-bars">
      {rows.map((row) => (
        <div className="vx-bar-row" key={row.key}>
          <span title={row.label}>{row.label}</span>
          <span className="vx-bar-track">
            <i style={{ width: `${Math.max(3, (row.value / max) * 100)}%` }} />
          </span>
          <span>{row.display}</span>
        </div>
      ))}
    </div>
  );
}
