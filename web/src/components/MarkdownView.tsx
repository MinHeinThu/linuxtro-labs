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

const HEADING_RE = /^(#{1,6})\s+(.*)$/;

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

    const heading = HEADING_RE.exec(trimmed);
    if (heading) {
      const level = heading[1].length;
      const content = renderInline(heading[2]);
      if (level === 1) elements.push(<h2 key={key++}>{content}</h2>);
      else if (level === 2) elements.push(<h3 key={key++}>{content}</h3>);
      else if (level === 3) elements.push(<h4 key={key++}>{content}</h4>);
      else elements.push(<h5 key={key++}>{content}</h5>);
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
      !HEADING_RE.test(lines[i].trim()) &&
      !lines[i].trim().startsWith("```") &&
      !lines[i].trim().startsWith("> ") &&
      !/^(\d+\.|-)\s+/.test(lines[i].trim())
    ) {
      paraLines.push(lines[i].trim());
      i++;
    }
    // Safety net: every loop pass MUST consume at least one line. If no branch above
    // recognised this line, render it as plain text so the parser can never spin forever.
    if (paraLines.length === 0) {
      paraLines.push(trimmed);
      i++;
    }
    elements.push(<p key={key++}>{renderInline(paraLines.join(" "))}</p>);
  }

  return <div className="md-body">{elements}</div>;
}
