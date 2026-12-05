import React, { useEffect, useState } from 'react';
import {
  adminFieldLabels,
  formatAdminCell,
  getStatusTone,
  isCodeField,
  isNumericField,
} from './admin-format';

export function OverviewRows({
  title,
  subtitle,
  path,
  token,
  branch,
  open,
}: {
  title: string;
  subtitle?: string;
  path: string;
  token: string;
  branch: string;
  open: () => void;
}) {
  const [rows, setRows] = useState<Record<string, unknown>[]>();
  const [error, setError] = useState(false);
  const [revision, setRevision] = useState(0);

  useEffect(() => {
    const controller = new AbortController();
    setRows(undefined);
    setError(false);
    fetch('/api/v1/admin/' + path + '?branch_id=' + encodeURIComponent(branch), {
      headers: { Authorization: 'Bearer ' + token },
      signal: controller.signal,
    })
      .then(async (response) => {
        if (!response.ok) throw new Error();
        const data = await response.json();
        if (!Array.isArray(data.items)) throw new Error();
        if (!controller.signal.aborted) setRows(data.items.slice(0, 5));
      })
      .catch(() => {
        if (!controller.signal.aborted) setError(true);
      });
    return () => controller.abort();
  }, [path, branch, token, revision]);

  return (
    <section className="card feed-card">
      <div className="panel-heading">
        <div>
          <h2>{title}</h2>
          {subtitle && <p>{subtitle}</p>}
        </div>
        <button className="button sm subtle" onClick={open}>
          Mở danh sách
        </button>
      </div>

      {error ? (
        <div className="empty-state" role="alert">
          Không tải được dữ liệu hoặc tài khoản chưa được phân quyền mục này.{' '}
          <button className="text-button" onClick={() => setRevision((v) => v + 1)}>
            Thử lại
          </button>
        </div>
      ) : !rows ? (
        <div className="skeleton-stack" aria-label="Đang tải dữ liệu">
          <div className="skeleton-line" />
          <div className="skeleton-line" />
          <div className="skeleton-line" />
        </div>
      ) : !rows.length ? (
        <div className="overview-empty">Chưa phát sinh bản ghi tại chi nhánh này.</div>
      ) : (
        <div className="table-scroll">
          <table>
            <thead>
              <tr>
                {Object.keys(rows[0]).map((k) => (
                  <th
                    key={k}
                    className={isNumericField(k, rows[0][k]) ? 'numeric' : undefined}
                  >
                    {adminFieldLabels[k] ?? k}
                  </th>
                ))}
              </tr>
            </thead>
            <tbody>
              {rows.map((row, i) => (
                <tr key={i} className="clickable-row" onClick={open}>
                  {Object.entries(row).map(([k, v]) => {
                    const tone = getStatusTone(k, v);
                    const formatted = formatAdminCell(k, v);
                    const numeric = isNumericField(k, v);
                    return (
                      <td key={k} className={numeric ? 'numeric' : undefined}>
                        {tone ? (
                          <span className={`status-pill ${tone}`}>{formatted}</span>
                        ) : isCodeField(k) ? (
                          <span className="code-cell">{formatted}</span>
                        ) : (
                          formatted
                        )}
                      </td>
                    );
                  })}
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </section>
  );
}
