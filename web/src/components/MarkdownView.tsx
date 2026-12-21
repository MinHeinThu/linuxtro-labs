import type { ReactNode } from "react";

function renderInline(text: string): ReactNode[] {
  const tokens: ReactNode[] = [];
  const pattern = /(`[^`]+`|\*\*[^*]+\*\*)/g;
  let lastIndex = 0;
  let match: RegExpExecArray | null;
  let key = 0;

  while ((match = pattern.exec(text)) !== null) {
    if (match.index > lastIndex) {
      tokens.push(text.slice(lastIndex, match.index));
    }
    const raw = match[0];
    if (raw.startsWith("`")) {
      tokens.push(<code key={key++}>{raw.slice(1, -1)}</code>);
    } else if (raw.startsWith("**")) {
      tokens.push(<strong key={key++}>{raw.slice(2, -2)}</strong>);
    }
    lastIndex = match.index + raw.length;
  }

  if (lastIndex < text.length) {
    tokens.push(text.slice(lastIndex));
  }
  return tokens;
}

export function MarkdownView({ markdown }: { markdown: string }) {
  const lines = markdown.replace(/\r\n/g, "\n").split("\n");
  const elements: ReactNode[] = [];
  let i = 0;
  let key = 0;

  while (i < lines.length) {
    const line = lines[i];
    const trimmed = line.trim();

    if (!trimmed) {
      i++;
      continue;
    }

    if (trimmed.startsWith("```")) {
      const codeLines: string[] = [];
      i++;
      while (i < lines.length && !lines[i].trim().startsWith("```")) {
        codeLines.push(lines[i]);
        i++;
      }
      i++; // skip closing fence
      elements.push(
        <pre key={key++}>
          <code>{codeLines.join("\n")}</code>
        </pre>
      );
      continue;
    }

    if (trimmed.startsWith("# ")) {
      elements.push(<h2 key={key++}>{renderInline(trimmed.slice(2))}</h2>);
      i++;
      continue;
    }

    if (trimmed.startsWith("## ")) {
      elements.push(<h3 key={key++}>{renderInline(trimmed.slice(3))}</h3>);
      i++;
      continue;
    }

    if (trimmed.startsWith("> ")) {
      const quoteLines: string[] = [];
      while (i < lines.length && lines[i].trim().startsWith("> ")) {
        quoteLines.push(lines[i].trim().slice(2));
        i++;
      }
      elements.push(
        <div className="md-quote" key={key++}>
          {quoteLines.map((q, idx) => (
            <div key={idx}>{renderInline(q)}</div>
          ))}
        </div>
      );
      continue;
    }

    if (/^\d+\.\s+/.test(trimmed)) {
      const items: ReactNode[] = [];
      while (i < lines.length) {
        const cur = lines[i].trim();
        if (/^\d+\.\s+/.test(cur)) {
          items.push(<li key={items.length}>{renderInline(cur.replace(/^\d+\.\s+/, ""))}</li>);
          i++;
        } else if (/^-\s+/.test(cur) && lines[i].startsWith("   ")) {
          items.push(
            <li key={items.length} style={{ listStyleType: "disc", marginLeft: 18 }}>
              {renderInline(cur.replace(/^-\s+/, ""))}
            </li>
          );
          i++;
        } else {
          break;
        }
      }
      elements.push(<ol key={key++}>{items}</ol>);
      continue;
    }

    if (/^-\s+/.test(trimmed)) {
      const items: ReactNode[] = [];
      while (i < lines.length && /^-\s+/.test(lines[i].trim())) {
        items.push(<li key={items.length}>{renderInline(lines[i].trim().replace(/^-\s+/, ""))}</li>);
        i++;
      }
      elements.push(<ul key={key++}>{items}</ul>);
      continue;
    }

    const paraLines: string[] = [];
    while (
      i < lines.length &&
      lines[i].trim() !== "" &&
      !lines[i].trim().startsWith("#") &&
      !lines[i].trim().startsWith("```") &&
      !lines[i].trim().startsWith("> ") &&
      !/^(\d+\.|-)\s+/.test(lines[i].trim())
    ) {
      paraLines.push(lines[i].trim());
      i++;
    }
    elements.push(<p key={key++}>{renderInline(paraLines.join(" "))}</p>);
  }

  return <div className="md-body">{elements}</div>;
}
