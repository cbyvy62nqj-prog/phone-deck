// Shared by the phone app and the editor on the Mac.
const I={play:'<path d="M5 5l8 7-8 7zM16 5v14M20 5v14"/>',prev:'<path d="M19 5l-10 7 10 7zM5 5v14"/>',next:'<path d="M5 5l10 7-10 7zM19 5v14"/>',
mute:'<path d="M4 9v6h4l5 4V5L8 9zM16.5 9a4 4 0 010 6M19 6.5a8 8 0 010 11"/>',muteOff:'<path d="M4 9v6h4l5 4V5L8 9zM17 9.5l5 5M22 9.5l-5 5"/>',
mic:'<rect x="9" y="3" width="6" height="11" rx="3"/><path d="M5 11a7 7 0 0014 0M12 18v3"/>',micOff:'<rect x="9" y="3" width="6" height="11" rx="3"/><path d="M5 11a7 7 0 0014 0M12 18v3M4 4l16 16"/>',
displaysleep:'<rect x="3" y="4" width="18" height="13" rx="2"/><path d="M9 21h6"/>',lock:'<rect x="5" y="11" width="14" height="10" rx="2"/><path d="M8 11V8a4 4 0 018 0v3"/>',
url:'<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c3 3 3 15 0 18M12 3c-3 3-3 15 0 18"/>',hotkey:'<rect x="2" y="6" width="20" height="12" rx="2"/><path d="M6 10h.01M10 10h.01M14 10h.01M18 10h.01M8 14h8"/>',
shortcut:'<path d="M12 3l9 5-9 5-9-5zM3 13l9 5 9-5"/>',undo:'<path d="M8 5L4 9l4 4M4 9h10a5 5 0 010 10h-3"/>',copy:'<rect x="8" y="8" width="12" height="12" rx="2"/><path d="M16 8V6a2 2 0 00-2-2H6a2 2 0 00-2 2v8a2 2 0 002 2h2"/>',
paste:'<rect x="5" y="5" width="14" height="16" rx="2"/><path d="M9 3h6v4H9zM12 11v6M9.5 14.5L12 17l2.5-2.5"/>',save:'<path d="M12 4v11M7 11l5 5 5-5M4 20h16"/>',close:'<path d="M6 6l12 12M18 6L6 18"/>',
search:'<circle cx="11" cy="11" r="6"/><path d="M20 20l-4.5-4.5"/>',shot:'<path d="M4 8V5a1 1 0 011-1h3M16 4h3a1 1 0 011 1v3M20 16v3a1 1 0 01-1 1h-3M8 20H5a1 1 0 01-1-1v-3"/><circle cx="12" cy="12" r="3"/>',
home:'<path d="M4 11l8-7 8 7M6 10v10h12V10"/>',text:'<path d="M5 6h14M12 6v13M9 19h6"/>',open:'<path d="M3 7a2 2 0 012-2h4l2 2h8a2 2 0 012 2v8a2 2 0 01-2 2H5a2 2 0 01-2-2z"/>',
page:'<rect x="4" y="4" width="7" height="7" rx="1.5"/><rect x="13" y="4" width="7" height="7" rx="1.5"/><rect x="4" y="13" width="7" height="7" rx="1.5"/><path d="M14 16.5h6M17.5 14l2.5 2.5-2.5 2.5"/>',
timer:'<circle cx="12" cy="13" r="8"/><path d="M12 9v4l3 2M9 2h6"/>',multi:'<path d="M4 6h10M4 12h10M4 18h10M18 8v9M15.5 14.5L18 17l2.5-2.5"/>',
volup:'<path d="M4 9v6h4l5 4V5L8 9zM19 9v6M16 12h6"/>',voldown:'<path d="M4 9v6h4l5 4V5L8 9zM16 12h6"/>',dark:'<path d="M20 14A8.5 8.5 0 0110 4a8.5 8.5 0 1010 10z"/>',
awake:'<path d="M5 9h11v5a5 5 0 01-5 5h-1a5 5 0 01-5-5zM16 10h2a2.5 2.5 0 010 5h-2M8 3v3M12 3v3"/>',sleep:'<path d="M5 6h7l-7 8h7M14 12h5l-5 6h5"/>',saver:'<rect x="3" y="4" width="18" height="13" rx="2"/><path d="M7 13l3-4 3 3 2-2 2 3M9 21h6"/>',
desktop:'<rect x="3" y="4" width="18" height="13" rx="2"/><path d="M9 21h6M12 7v6M9.5 10.5L12 13l2.5-2.5"/>',lefthalf:'<rect x="3" y="5" width="18" height="14" rx="2"/><path d="M12 5v14M6 9v6"/>',
righthalf:'<rect x="3" y="5" width="18" height="14" rx="2"/><path d="M12 5v14M18 9v6"/>',fill:'<rect x="3" y="5" width="18" height="14" rx="2"/><path d="M8 10V9h2M16 14v1h-2M14 9h2v1M10 15H8v-1"/>',
left:'<path d="M20 12H5M11 6l-6 6 6 6"/>',right:'<path d="M4 12h15M13 6l6 6-6 6"/>'}
const HOT={'cmd+z':'undo','cmd+c':'copy','cmd+v':'paste','cmd+s':'save','cmd+w':'close','cmd+q':'close','cmd+space':'search','cmd+shift+5':'shot','cmd+shift+4':'shot','cmd+shift+3':'shot','fn+ctrl+left':'lefthalf','fn+ctrl+right':'righthalf','fn+ctrl+f':'fill','ctrl+left':'left','ctrl+right':'right'}
const COLORS={red:'#7a2a2a',orange:'#7a4a1e',yellow:'#6b5a1a',green:'#24603c',teal:'#1d5b60',blue:'#28508a',purple:'#553a86',pink:'#7a2f5c'}
function iconFor(k,iconURL){
 if(k.type=='app'||k.type=='quit'||(k.type=='open'&&k.target.endsWith('.app'))){const i=new Image;i.alt='';i.draggable=false;i.src=iconURL(k.target);if(k.type=='quit')i.style.filter='grayscale(1)';return i}
 const n=k.type=='system'?k.target:k.type=='hotkey'?HOT[k.target.toLowerCase().replace(/\s/g,'')]||'hotkey':k.type
 const d=document.createElement('div');d.innerHTML='<svg viewBox="0 0 24 24" aria-hidden="true">'+(I[n]||I.hotkey)+'</svg>';return d.firstChild}
