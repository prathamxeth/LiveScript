/**
 * LiveScript — Native macOS Voice Translation
 * Video-Accurate Scroll Driver & Interactive Pixel Canvas (WhatsApp -> Teams -> Discord -> Zoom)
 */

document.addEventListener('DOMContentLoaded', () => {
  // Elements
  const canvas = document.getElementById('pixel-canvas');
  const cursorPixel = document.getElementById('cursor-pixel');
  const stickerImg = document.getElementById('active-sticker-img');
  const glitchSlices = document.getElementById('glitch-slices');
  const sweepLine = document.getElementById('stage-sweep-line');
  const indexLabel = document.getElementById('slide-index-label');

  const headlines = document.querySelectorAll('.headline-item');
  const editorials = document.querySelectorAll('.editorial-copy');
  const navItems = document.querySelectorAll('.nav-item');
  const scrollSteps = document.querySelectorAll('.scroll-step');

  // Slide Data
  const SLIDES = [
    {
      index: 0,
      label: '01',
      name: 'WhatsApp',
      sticker: 'stickers/whatsapp.png'
    },
    {
      index: 1,
      label: '02',
      name: 'Teams',
      sticker: 'stickers/teams.png'
    },
    {
      index: 2,
      label: '03',
      name: 'Discord',
      sticker: 'stickers/discord.png'
    },
    {
      index: 3,
      label: '04',
      name: 'Zoom',
      sticker: 'stickers/zoom.png'
    }
  ];

  let currentSlideIndex = 0;
  let isGlitching = false;

  // 1. Switch Slide State
  function setSlide(index, triggerGlitch = true) {
    if (index === currentSlideIndex && stickerImg.src.includes(SLIDES[index].sticker)) {
      return;
    }

    currentSlideIndex = index;
    const slide = SLIDES[index];

    // Glitch effect on transition
    if (triggerGlitch && !isGlitching) {
      isGlitching = true;
      glitchSlices.classList.add('active');
      stickerImg.style.opacity = '0';
      stickerImg.style.transform = 'scale(0.94)';

      setTimeout(() => {
        stickerImg.src = slide.sticker;
        stickerImg.alt = `${slide.name} Live Voice Translation Sticker`;
        stickerImg.style.opacity = '1';
        stickerImg.style.transform = 'scale(1)';
      }, 120);

      setTimeout(() => {
        glitchSlices.classList.remove('active');
        isGlitching = false;
      }, 360);
    } else {
      stickerImg.src = slide.sticker;
    }

    // Update Label
    indexLabel.textContent = slide.label;

    // Update Headline
    headlines.forEach(h => {
      h.classList.toggle('active', parseInt(h.dataset.index, 10) === index);
    });

    // Update Editorial Text
    editorials.forEach(e => {
      e.classList.toggle('active', parseInt(e.dataset.index, 10) === index);
    });

    // Update Nav
    navItems.forEach(n => {
      n.classList.toggle('active', parseInt(n.dataset.slide, 10) === index);
    });
  }

  let isNavigating = false;
  let navTargetIdx = null;

  // 2. Scroll Driver with Sweep Line
  function onScroll() {
    const scrollY = window.scrollY;
    const windowH = window.innerHeight;
    const docH = document.documentElement.scrollHeight - windowH;

    if (docH <= 0) return;

    // Compute progress 0.0 -> 3.0 across 4 steps
    const rawProgress = (scrollY / docH) * 3;
    const activeIdx = Math.min(3, Math.max(0, Math.round(rawProgress)));

    // Sweep Line Vertical Coordinate:
    // Moves across the screen as you scroll between slides
    const segmentProgress = rawProgress % 1;
    let sweepY = 100 - (segmentProgress * 100);
    if (activeIdx === 3 && rawProgress >= 2.95) {
      sweepLine.style.opacity = '0';
    } else {
      sweepLine.style.opacity = '0.35';
      sweepLine.style.transform = `translateY(${sweepY}vh)`;
    }

    if (isNavigating) {
      if (Math.abs(rawProgress - navTargetIdx) < 0.08 || scrollY <= 2 || scrollY >= docH - 2) {
        isNavigating = false;
      }
      return;
    }

    if (activeIdx !== currentSlideIndex) {
      setSlide(activeIdx, true);
    }
  }

  window.addEventListener('scroll', onScroll, { passive: true });

  // Precise Navigation Controller
  function navigateToSlide(targetIdx) {
    const windowH = window.innerHeight;
    const docH = document.documentElement.scrollHeight - windowH;

    isNavigating = true;
    navTargetIdx = targetIdx;

    setSlide(targetIdx, true);

    if (docH > 0) {
      const targetScrollY = (targetIdx / 3) * docH;
      window.scrollTo({
        top: targetScrollY,
        behavior: 'smooth'
      });
    }

    setTimeout(() => {
      isNavigating = false;
    }, 700);
  }

  // 3. Top Navigation Clicks
  navItems.forEach(item => {
    item.addEventListener('click', () => {
      const targetIdx = parseInt(item.dataset.slide, 10);
      navigateToSlide(targetIdx);
    });
  });

  const brandLogo = document.getElementById('brand-logo');
  if (brandLogo) {
    brandLogo.addEventListener('click', () => {
      navigateToSlide(0);
    });
  }

  // 4. Keyboard Navigation (Arrow Keys)
  window.addEventListener('keydown', (e) => {
    if (e.key === 'ArrowDown' || e.key === 'PageDown') {
      if (currentSlideIndex < 3) {
        e.preventDefault();
        navigateToSlide(currentSlideIndex + 1);
      }
    } else if (e.key === 'ArrowUp' || e.key === 'PageUp') {
      if (currentSlideIndex > 0) {
        e.preventDefault();
        navigateToSlide(currentSlideIndex - 1);
      }
    }
  });

  // 5. Interactive Pixel Cursor Follower (26x26 Grid)
  if (canvas && cursorPixel) {
    canvas.addEventListener('mouseenter', () => {
      cursorPixel.style.display = 'block';
    });

    canvas.addEventListener('mouseleave', () => {
      cursorPixel.style.display = 'none';
    });

    canvas.addEventListener('mousemove', (e) => {
      const rect = canvas.getBoundingClientRect();
      const clientX = e.clientX - rect.left;
      const clientY = e.clientY - rect.top;

      if (clientX >= 0 && clientX <= rect.width && clientY >= 0 && clientY <= rect.height) {
        const col = Math.floor((clientX / rect.width) * 26);
        const row = Math.floor((clientY / rect.height) * 26);

        const cellW = rect.width / 26;
        const cellH = rect.height / 26;

        cursorPixel.style.width = `${cellW}px`;
        cursorPixel.style.height = `${cellH}px`;
        cursorPixel.style.left = `${col * cellW}px`;
        cursorPixel.style.top = `${row * cellH}px`;
      }
    });

    // Click canvas for pixel bounce
    canvas.addEventListener('click', () => {
      stickerImg.style.transform = 'scale(0.92)';
      setTimeout(() => {
        stickerImg.style.transform = 'scale(1.04)';
        setTimeout(() => {
          stickerImg.style.transform = 'scale(1)';
        }, 120);
      }, 90);
    });
  }

  // 6. Free-Roaming Interactive Floating Download Pill
  function initFloatingDownloadPill() {
    const pill = document.getElementById('floating-download-pill');
    if (!pill) return;

    let width = pill.offsetWidth || 230;
    let height = pill.offsetHeight || 44;

    function getBounds() {
      const minX = 16;
      const maxX = Math.max(minX + 50, window.innerWidth - width - 16);
      const minY = 56;
      const maxY = Math.max(minY + 50, window.innerHeight - 46 - height);
      return { minX, maxX, minY, maxY };
    }

    let bounds = getBounds();

    // Initial position in bottom-right quadrant
    let posX = Math.min(bounds.maxX - 40, Math.max(bounds.minX, window.innerWidth * 0.65));
    let posY = Math.min(bounds.maxY - 40, Math.max(bounds.minY, window.innerHeight * 0.68));

    // Cruising speeds
    const targetSpeed = 1.35;
    let dirX = 1;
    let dirY = -0.8;
    const dLen = Math.hypot(dirX, dirY) || 1;
    dirX /= dLen;
    dirY /= dLen;

    let vx = dirX * targetSpeed;
    let vy = dirY * targetSpeed;

    let isHovered = false;
    let isDragging = false;
    let dragStartX = 0;
    let dragStartY = 0;
    let dragOrigX = 0;
    let dragOrigY = 0;
    let hasDraggedFar = false;
    let lastPointerX = 0;
    let lastPointerY = 0;
    let lastPointerTime = performance.now();
    let pointerVelocityX = 0;
    let pointerVelocityY = 0;

    // Measure pill dimensions once rendered
    requestAnimationFrame(() => {
      width = pill.offsetWidth || 230;
      height = pill.offsetHeight || 44;
      bounds = getBounds();
    });

    window.addEventListener('resize', () => {
      bounds = getBounds();
      posX = Math.min(bounds.maxX, Math.max(bounds.minX, posX));
      posY = Math.min(bounds.maxY, Math.max(bounds.minY, posY));
    });

    // Physics Animation Loop
    function updatePhysics() {
      if (!isDragging) {
        if (isHovered) {
          // Decelerate smoothly to a stop on hover for effortless clicking
          vx *= 0.85;
          vy *= 0.85;
        } else {
          // Accelerate toward cruising speed
          const currentSpeed = Math.hypot(vx, vy);
          if (currentSpeed < 0.2) {
            vx = dirX * 0.4;
            vy = dirY * 0.4;
          }
          vx += (dirX * targetSpeed - vx) * 0.05;
          vy += (dirY * targetSpeed - vy) * 0.05;
        }

        posX += vx;
        posY += vy;

        // Collision bounds check & bounce
        bounds = getBounds();

        if (posX <= bounds.minX) {
          posX = bounds.minX;
          dirX = Math.abs(dirX);
          vx = Math.abs(vx) * 0.95;
          dirY += (Math.random() - 0.5) * 0.3;
        } else if (posX >= bounds.maxX) {
          posX = bounds.maxX;
          dirX = -Math.abs(dirX);
          vx = -Math.abs(vx) * 0.95;
          dirY += (Math.random() - 0.5) * 0.3;
        }

        if (posY <= bounds.minY) {
          posY = bounds.minY;
          dirY = Math.abs(dirY);
          vy = Math.abs(vy) * 0.95;
          dirX += (Math.random() - 0.5) * 0.3;
        } else if (posY >= bounds.maxY) {
          posY = bounds.maxY;
          dirY = -Math.abs(dirY);
          vy = -Math.abs(vy) * 0.95;
          dirX += (Math.random() - 0.5) * 0.3;
        }

        const norm = Math.hypot(dirX, dirY) || 1;
        dirX /= norm;
        dirY /= norm;
      }

      // Dynamic tilt based on horizontal velocity + gentle floating wave
      const tilt = Math.max(-8, Math.min(8, vx * 4)) + (isHovered ? 0 : Math.sin(performance.now() * 0.003) * 1.5);
      const scale = isHovered ? 1.06 : 1.0;

      pill.style.transform = `translate3d(${posX.toFixed(1)}px, ${posY.toFixed(1)}px, 0) rotate(${tilt.toFixed(2)}deg) scale(${scale})`;

      requestAnimationFrame(updatePhysics);
    }

    requestAnimationFrame(updatePhysics);

    // Hover Events
    pill.addEventListener('mouseenter', () => {
      isHovered = true;
      pill.classList.add('hovered');
    });

    pill.addEventListener('mouseleave', () => {
      isHovered = false;
      pill.classList.remove('hovered');
    });

    // Drag & Throw Events
    function onPointerDown(e) {
      if (e.button !== 0 && e.type === 'mousedown') return;
      isDragging = true;
      hasDraggedFar = false;
      pill.classList.add('dragging');

      const clientX = e.touches ? e.touches[0].clientX : e.clientX;
      const clientY = e.touches ? e.touches[0].clientY : e.clientY;

      dragStartX = clientX;
      dragStartY = clientY;
      dragOrigX = posX;
      dragOrigY = posY;

      lastPointerX = clientX;
      lastPointerY = clientY;
      lastPointerTime = performance.now();
      pointerVelocityX = 0;
      pointerVelocityY = 0;

      window.addEventListener('mousemove', onPointerMove, { passive: false });
      window.addEventListener('touchmove', onPointerMove, { passive: false });
      window.addEventListener('mouseup', onPointerUp);
      window.addEventListener('touchend', onPointerUp);
    }

    function onPointerMove(e) {
      if (!isDragging) return;

      const clientX = e.touches ? e.touches[0].clientX : e.clientX;
      const clientY = e.touches ? e.touches[0].clientY : e.clientY;

      const deltaX = clientX - dragStartX;
      const deltaY = clientY - dragStartY;

      if (Math.hypot(deltaX, deltaY) > 6) {
        hasDraggedFar = true;
      }

      bounds = getBounds();
      posX = Math.min(bounds.maxX, Math.max(bounds.minX, dragOrigX + deltaX));
      posY = Math.min(bounds.maxY, Math.max(bounds.minY, dragOrigY + deltaY));

      const now = performance.now();
      const dt = Math.max(10, now - lastPointerTime);
      pointerVelocityX = ((clientX - lastPointerX) / dt) * 16;
      pointerVelocityY = ((clientY - lastPointerY) / dt) * 16;

      lastPointerX = clientX;
      lastPointerY = clientY;
      lastPointerTime = now;
    }

    function onPointerUp() {
      if (!isDragging) return;
      isDragging = false;
      pill.classList.remove('dragging');

      window.removeEventListener('mousemove', onPointerMove);
      window.removeEventListener('touchmove', onPointerMove);
      window.removeEventListener('mouseup', onPointerUp);
      window.removeEventListener('touchend', onPointerUp);

      if (hasDraggedFar) {
        const throwSpeed = Math.hypot(pointerVelocityX, pointerVelocityY);
        if (throwSpeed > 0.5) {
          const clampedSpeed = Math.min(4.0, throwSpeed);
          vx = (pointerVelocityX / throwSpeed) * clampedSpeed;
          vy = (pointerVelocityY / throwSpeed) * clampedSpeed;
          dirX = vx / clampedSpeed;
          dirY = vy / clampedSpeed;
        }
      }
    }

    pill.addEventListener('mousedown', onPointerDown);
    pill.addEventListener('touchstart', onPointerDown, { passive: true });

    pill.addEventListener('click', (e) => {
      if (hasDraggedFar) {
        e.preventDefault();
        e.stopPropagation();
        hasDraggedFar = false;
      }
    });
  }

  // Apple Light / Dark Liquid Glass Theme Controller
  function initThemeToggle() {
    const themeBtn = document.getElementById('theme-toggle-btn');
    const themeLabel = document.getElementById('theme-toggle-label');

    function getSystemTheme() {
      return window.matchMedia && window.matchMedia('(prefers-color-scheme: dark)').matches ? 'dark' : 'light';
    }

    function applyTheme(theme, save = true) {
      document.documentElement.setAttribute('data-theme', theme);
      if (themeLabel) {
        themeLabel.textContent = theme === 'dark' ? 'Dark' : 'Light';
      }
      if (themeBtn) {
        themeBtn.setAttribute('title', `Switch to ${theme === 'dark' ? 'Light' : 'Dark'} Mode`);
        themeBtn.setAttribute('aria-label', `Current mode: ${theme}. Click to switch to ${theme === 'dark' ? 'Light' : 'Dark'} mode`);
      }
      if (save) {
        try {
          localStorage.setItem('livescript-theme', theme);
        } catch (e) {
          // ignore localStorage storage errors
        }
      }
    }

    // Determine initial theme: saved preference -> system preference
    let savedTheme = null;
    try {
      savedTheme = localStorage.getItem('livescript-theme');
    } catch (e) {}

    const initialTheme = (savedTheme === 'dark' || savedTheme === 'light') ? savedTheme : getSystemTheme();
    applyTheme(initialTheme, false);

    if (themeBtn) {
      themeBtn.addEventListener('click', () => {
        const current = document.documentElement.getAttribute('data-theme') || getSystemTheme();
        const next = current === 'dark' ? 'light' : 'dark';
        applyTheme(next, true);
      });
    }

    // Listen for OS scheme changes if user hasn't overridden
    if (window.matchMedia) {
      window.matchMedia('(prefers-color-scheme: dark)').addEventListener('change', (e) => {
        try {
          if (!localStorage.getItem('livescript-theme')) {
            applyTheme(e.matches ? 'dark' : 'light', false);
          }
        } catch (err) {}
      });
    }
  }

  // Initial State (Slide 0: WhatsApp)
  setSlide(0, false);
  initFloatingDownloadPill();
  initThemeToggle();
});

