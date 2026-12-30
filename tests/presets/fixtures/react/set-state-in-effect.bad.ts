import { useEffect, useState } from "react";

export function useTitle(title: string) {
  const [label, setLabel] = useState("");
  useEffect(() => {
    setLabel(title.trim());
  }, [title]);
  return label;
}
