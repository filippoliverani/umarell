// Renders one line of README markdown for the page: code spans and links, nothing else.
const escapes = { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" };

export function html(markdown) {
  return markdown
    .replace(/[&<>"]/g, (char) => escapes[char])
    .replace(/\[([^\]]+)\]\(([^)\s]+)\)/g, '<a href="$2">$1</a>')
    .replace(/`([^`]+)`/g, "<code>$1</code>");
}
