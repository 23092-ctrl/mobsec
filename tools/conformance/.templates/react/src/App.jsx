import { useState } from 'react';

export default function App() {
  const [count, setCount] = useState(0);
  return (
    <main>
      <h1>demo</h1>
      <button onClick={() => setCount((c) => c + 1)}>Compteur : {count}</button>
    </main>
  );
}
