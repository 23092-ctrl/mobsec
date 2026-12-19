const btn = document.getElementById('btn');
let clicks = 0;
btn.addEventListener('click', () => {
  clicks += 1;
  btn.textContent = `Clicked ${clicks} times`;
});
