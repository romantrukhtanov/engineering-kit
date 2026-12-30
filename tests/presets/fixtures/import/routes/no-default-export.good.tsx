export const loader = () => "Shelf";
export const action = loader;
export const clientLoader = loader;
export const clientAction = loader;
export const middleware = loader;
export const clientMiddleware = loader;
export const meta = loader;
export const links = loader;
export const headers = loader;
export const handle = { crumb: "Shelf" };
export const shouldRevalidate = () => false;

export default function Shelf() {
  return <output>Ready</output>;
}
