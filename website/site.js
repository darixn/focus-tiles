const monitor = document.getElementById('monitor');
const windows = monitor.querySelectorAll('.win');

function choose(buttons, picked) {
  buttons.forEach(b => {
    b.classList.toggle('on', b === picked);
    b.setAttribute('aria-pressed', b === picked);
  });
}

const layoutButtons = document.querySelectorAll('[data-pick]');
let touched = false;
layoutButtons.forEach(button => button.addEventListener('click', () => {
  touched = true;
  monitor.dataset.layout = button.dataset.pick;
  choose(layoutButtons, button);
}));

// Cycle through the layouts until the visitor takes over.
if (!matchMedia('(prefers-reduced-motion: reduce)').matches) {
  let index = 0;
  const timer = setInterval(() => {
    if (touched) return clearInterval(timer);
    index = (index + 1) % layoutButtons.length;
    monitor.dataset.layout = layoutButtons[index].dataset.pick;
    choose(layoutButtons, layoutButtons[index]);
  }, 3200);
}

function focusWindow(target) {
  windows.forEach(w => w.classList.toggle('focused', w === target));
}
focusWindow(windows[1]);
windows.forEach(w => w.addEventListener('click', () => { touched = true; focusWindow(w); }));

// Browsers can restore the checkbox and slider on reload without firing an event,
// so apply their current values on load as well as on change.
const dim = document.getElementById('dim');
const strength = document.getElementById('strength');
function applyDimming() {
  monitor.classList.toggle('dim', dim.checked);
  document.documentElement.style.setProperty('--dim', strength.value / 100);
}
dim.addEventListener('change', () => { touched = true; applyDimming(); });
strength.addEventListener('input', applyDimming);
addEventListener('pageshow', applyDimming);
applyDimming();

const captions = {
  layouts: 'Every layout at a glance, with a picture of your monitor.',
  editor: 'Drag, resize and snap tiles before anything moves on your desktop.',
  snapping: 'Each position drawn, with its shortcut.',
  dimming: 'Choose how far the background fades.',
  focus: 'Timed sessions that keep distractions hidden.',
  rules: 'Apps that always open in the same place.',
  monitors: 'Pick what happens when your monitors change.',
  general: 'Startup, sharing and permissions.',
};
const shot = document.getElementById('shot');
const shotButtons = document.querySelectorAll('[data-shot]');
shotButtons.forEach(button => button.addEventListener('click', () => {
  const name = button.dataset.shot;
  shot.src = `img/${name}.png`;
  shot.alt = `The ${button.textContent} screen`;
  document.getElementById('caption').textContent = captions[name];
  choose(shotButtons, button);
}));
