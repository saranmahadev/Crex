(() => {
  const $ = id => document.getElementById(id);
  const L = 100000, CR = 10000000;
  const fmt = v => Number((v / CR).toFixed(2)) + ' Cr';
  let price = 4 * CR, leader = 'Rao Royals', timer, sold = false;
  const step = 25 * L, cap = 15 * CR;
  function draw() {
    $('price').textContent = fmt(price);
    $('lead').textContent = sold ? 'Sold to ' + leader : leader === 'You' ? 'You are leading' : leader + ' lead';
    $('bid').textContent = 'Bid ' + fmt(price + step);
    $('bid').disabled = $('boost').disabled = sold || leader === 'You' || price + step > cap;
    $('hammer').textContent = sold ? 'Put up again' : 'Sold';
  }
  function add(team, amount) {
    price = amount; leader = team;
    const li = document.createElement('li');
    li.append(Object.assign(document.createElement('span'), {textContent: team}),
              Object.assign(document.createElement('span'), {textContent: fmt(amount)}));
    $('bids').prepend(li);
    while ($('bids').children.length > 3) $('bids').lastChild.remove();
    draw();
  }
  function mine(amount) {
    add('You', amount);
    clearTimeout(timer);
    if (amount < 9 * CR) timer = setTimeout(() => add('Harbour Hawks', price + step), 1400);
  }
  $('bid').onclick = () => mine(price + step);
  $('boost').onclick = () => mine(Math.min(price + 2 * CR, cap));
  $('hammer').onclick = () => {
    clearTimeout(timer);
    if (sold) { sold = false; price = 4 * CR; leader = 'Rao Royals'; $('bids').replaceChildren(); add(leader, price); }
    else { sold = true; draw(); }
  };
  draw();
})();
