export const Titles = ({ titles }: { titles: string[] }) => (
  <ul>{titles.map((title, index) => <li key={index}>{title}</li>)}</ul>
);
