export const Titles = ({ titles }: { titles: string[] }) => (
  <ul>{titles.map((title) => <li key={title}>{title}</li>)}</ul>
);
