import express from 'express';

const app = express();
const port = process.env.PORT ?? 3000;

app.get('/', (req, res) => {
  res.json({ message: 'Bonjour depuis demo' });
});

app.listen(port, '0.0.0.0', () => {
  console.log(`Serveur prêt sur http://localhost:${port}`);
});
