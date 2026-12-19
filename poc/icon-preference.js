'use strict';
// Keep surviving choices. Retired 02–08 IDs must not silently enable replacement artwork.
const iconSelection = {
  key: 'nowgether.brand.icon.v1',
  read() {
    try {
      const value = localStorage.getItem(this.key) || '';
      if (/^(01|09|10)$/.test(value)) return value;
      if (/^ring-0[235]$/.test(value)) return value.slice(5);
      if (/^tri-0[4678]$/.test(value)) return value.slice(4);
    } catch {}
    return null;
  },
  write(id) {
    if (!id) localStorage.removeItem(this.key);
    else localStorage.setItem(this.key, /^0[4678]$/.test(id) ? 'tri-' + id : /^0[235]$/.test(id) ? 'ring-' + id : id);
  },
  src(id, ext='svg') { return `icons/${id}.${ext}?v=4`; }
};
