export const Titles = ({ titles }: { titles: string[] }) => (
  <ul>{titles.map((title) => <li>{title}</li>)}</ul>
);
