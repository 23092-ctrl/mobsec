import express from 'express';

const app = express();
const port = process.env.PORT ?? 3000;

app.get('/', (req, res) => {
  res.json({ message: 'Hello from demo' });
});

app.listen(port, '0.0.0.0', () => {
  console.log(`Server ready on http://localhost:${port}`);
});
