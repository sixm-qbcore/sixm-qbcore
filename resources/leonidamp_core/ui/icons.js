// Pictures for items and menu rows: flat stamps on a 24 x 24 grid, one path each (even-odd fill).
// A menu item's `icon` is one of these names, or one of the aliases below.
'use strict';

const ICONS = {
	stamina: 'M13 1 2 14h8L8 23l14-14h-9l2-8Z',
	vision: 'M1 12Q12-5 23 12Q12 29 1 12ZM7 12a5 5 0 1 0 10 0a5 5 0 1 0-10 0ZM10 12a2 2 0 1 0 4 0a2 2 0 1 0-4 0Z',
  heart: 'M12 21.2S2 15.3 2 8.6A5.6 5.6 0 0 1 12 5.2a5.6 5.6 0 0 1 10 3.4c0 6.7-10 12.6-10 12.6z',
	mic: 'M9 5a3 3 0 0 1 6 0v6a3 3 0 0 1-6 0zM5 10h2v1a5 5 0 0 0 10 0v-1h2v1a7 7 0 0 1-6 6.93V20h3v2H8v-2h3v-2.07A7 7 0 0 1 5 11z',
	parcel: 'M3 7l9-4 9 4v10l-9 4-9-4zM12 5.2L6.6 7.6 12 10l5.4-2.4zM5 9.1v6.6l6 2.7v-6.6z',
	water: 'M10 2h4v3h-4zM9 6h6l1.5 3v11a2 2 0 0 1-2 2h-5a2 2 0 0 1-2-2V9zM9.3 11v5h5.4v-5z',
	drop: 'M12 2c4 5 6.5 8.4 6.5 12a6.5 6.5 0 0 1-13 0C5.5 10.4 8 7 12 2zM8 14a4 4 0 0 0 4 4v-1.6A2.4 2.4 0 0 1 9.6 14z',
	food: 'M3 10c0-4 4-6 9-6s9 2 9 6zM2.5 11.5h19V14h-19zM3 15.5h18V17a3 3 0 0 1-3 3H6a3 3 0 0 1-3-3z',
	bread: 'M6 5h12a3.5 3.5 0 0 1 2 6.3V19H4v-7.7A3.5 3.5 0 0 1 6 5zM8 8.5v2h8v-2z',
	coffee: 'M5 8h11v2h2a3 3 0 0 1 0 6h-2.3A5 5 0 0 1 11 20h-1a5 5 0 0 1-5-5zM16 12v2h2a1 1 0 0 0 0-2zM7.5 2h1.6v4H7.5zM11.5 2h1.6v4h-1.6z',
	beer: 'M5 8a3 3 0 0 1 3-4 4 4 0 0 1 6.5 0A2.5 2.5 0 0 1 16 8.5V10h2a2 2 0 0 1 2 2v4a2 2 0 0 1-2 2h-2v3H5zM16 12v4h2v-4zM8 11v7h1.6v-7zM11.4 11v7H13v-7z',
	phone: 'M7.5 2h9A1.5 1.5 0 0 1 18 3.5v17a1.5 1.5 0 0 1-1.5 1.5h-9A1.5 1.5 0 0 1 6 20.5v-17A1.5 1.5 0 0 1 7.5 2zM8 5v12h8V5zM11 18.5v1.5h2v-1.5z',
	radio: 'M7 1h1.8v6H17a1.5 1.5 0 0 1 1.5 1.5v12A1.5 1.5 0 0 1 17 22H8.5A1.5 1.5 0 0 1 7 20.5zM9.3 9.5v3.5h7V9.5zM9.3 15v1.2h7V15zM9.3 17.5v1.2h7v-1.2z',
	card: 'M3.5 5h17A1.5 1.5 0 0 1 22 6.5v11a1.5 1.5 0 0 1-1.5 1.5h-17A1.5 1.5 0 0 1 2 17.5v-11A1.5 1.5 0 0 1 3.5 5zM4 8v2.5h16V8zM5 14.5V16h5v-1.5z',
	id: 'M3.5 5h17A1.5 1.5 0 0 1 22 6.5v11a1.5 1.5 0 0 1-1.5 1.5h-17A1.5 1.5 0 0 1 2 17.5v-11A1.5 1.5 0 0 1 3.5 5zM4.5 7.5v9h6.5v-9zM7.75 8.5a1.7 1.7 0 1 1 0 3.4 1.7 1.7 0 0 1 0-3.4zM5.3 16.5c0-3 4.9-3 4.9 0zM13 8.5V10h6.5V8.5zM13 12v1.5h6.5V12z',
	key: 'M7 7a5 5 0 1 1-.01 0zM6 10.5a1.7 1.7 0 1 0 .01 0zM11.2 10.6H22v3h-1.8V16h-2.4v-2.4h-1.6V15h-2.2v-1.4h-2.7z',
	cash: 'M2 6h20v12H2zM12 8.5a3.5 3.5 0 1 0 .01 0zM4 8v2.2A2.2 2.2 0 0 0 6.2 8zM20 8h-2.2A2.2 2.2 0 0 0 20 10.2zM4 16h2.2A2.2 2.2 0 0 0 4 13.8zM20 16v-2.2A2.2 2.2 0 0 0 17.8 16z',
	wallet: 'M4 5h14a2 2 0 0 1 2 2v1h-6a4 4 0 0 0 0 8h6v1a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2zM14 10h8v4h-8a2 2 0 0 1 0-4z',
	bank: 'M12 2l10 5v2H2V7zM4 10.5h3v7H4zM10.5 10.5h3v7h-3zM17 10.5h3v7h-3zM2 19h20v3H2z',
	bandage: 'M4.2 13.7l9.5-9.5a4.3 4.3 0 0 1 6.1 6.1l-9.5 9.5a4.3 4.3 0 0 1-6.1-6.1zM9.2 11l3.8 3.8 2-2L11.2 9zM11.5 11.2h1.2v1.2h-1.2z',
	medkit: 'M9 4h6a1.5 1.5 0 0 1 1.5 1.5V7H20a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V9a2 2 0 0 1 2-2h3.5V5.5A1.5 1.5 0 0 1 9 4zM9.3 5.8V7h5.4V5.8zM10.7 9.5v2.7H8v2.6h2.7v2.7h2.6v-2.7H16v-2.6h-2.7V9.5z',
	pills: 'M8 3h8v3H8zM7 7.5h10V20a2 2 0 0 1-2 2H9a2 2 0 0 1-2-2zM9 11v6h6v-6zM11.2 12h1.6v1.2H14v1.6h-1.2V16h-1.6v-1.2H10v-1.6h1.2z',
	pick: 'M2.5 18.2L15.8 4.9c1.7-1.7 4.7-1.2 5.7.6l-1.6.9c-.6-.8-1.9-.9-2.7-.1L4.1 19.8zM9 20.5L20.5 9l1.2 1.2L10.2 21.7z',
	tool: 'M14.5 2.5a5.5 5.5 0 0 1 3 .3l-3 3 .5 3.2 3.2.5 3-3a5.5 5.5 0 0 1-7.2 7.2L7.2 20.5a2.5 2.5 0 0 1-3.6-3.6l6.8-6.8a5.5 5.5 0 0 1 4.1-7.6z',
	toolbox: 'M9 4h6a2 2 0 0 1 2 2v2h3a2 2 0 0 1 2 2v3H2v-3a2 2 0 0 1 2-2h3V6a2 2 0 0 1 2-2zM9 6v2h6V6zM2 14.5h6V16h3v-1.5h2V16h3v-1.5h6V20H2z',
	gun: 'M2 6h19v4.5h-7.5l-.6 2.5H9.8L8 20H3.2l2-9.5H2zM9.5 10.5l-.4 1.3h2.4l.3-1.3z',
	knife: 'M21.5 2.5c.5 4-1 7.5-4.5 11l-2.5 2.5-3-3zM10.3 14.2l1.5 1.5-1.5 1.5 1 1-1.3 1.3-1-1L5.5 22 2 18.5l3.5-3.5-1-1 1.3-1.3 1 1z',
	ammo: 'M4 8c0-3 1-5 2-6 1 1 2 3 2 6v9H4zM10 8c0-3 1-5 2-6 1 1 2 3 2 6v9h-4zM16 8c0-3 1-5 2-6 1 1 2 3 2 6v9h-4zM4 18.5h4V21H4zM10 18.5h4V21h-4zM16 18.5h4V21h-4z',
	bag: 'M5 3h14v2.5H5zM5.5 7h13l1 12.5A2.3 2.3 0 0 1 17.2 22H6.8a2.3 2.3 0 0 1-2.3-2.5zM7.5 14l-.5 5.5h10l-.5-5.5c-3 1.5-6-1.5-9 0z',
	paper: 'M5 2h10l4 4v16H5zM8 8.5V10h8V8.5zM8 12v1.5h8V12zM8 15.5V17h5v-1.5z',
	fuel: 'M8 2h7v2.5h-1V6h3l3 3v11a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h3V4.5H8zM8 10l3 4.5L8 19h2l2-3 2 3h2l-3-4.5L16 10h-2l-2 3-2-3z',
	fish: 'M2 6.5c2 .5 3.5 1.8 4.5 3.2C8.5 7.5 11 6 14 6c4 0 7 3 8 6-1 3-4 6-8 6-3 0-5.5-1.5-7.5-3.7C5.5 15.7 4 17 2 17.5c1-3.5 1-7.5 0-11zM17 10a1.2 1.2 0 1 0 .01 0z',
	fruit: 'M12.5 7c.2-2.5 1.5-4.5 4-5 .2 2.3-1 4.3-3 5 4-1 7.5 1.5 7.5 6s-3.5 9-6.5 9c-1 0-1.5-.5-2.5-.5s-1.5.5-2.5.5C6.5 22 3 17.5 3 13s3.5-7.5 8-6.2V4h1.5z',
	smoke: 'M2 15h14v4H2zM17.2 15h1.6v4h-1.6zM20 15h2v4h-2zM17 13c0-2-1-2.5-2.5-2.8C12.5 9.8 12 8.5 12 6.5h1.5c0 1.5.5 2 2 2.3 2 .4 3 1.7 3 4.2zM20.5 13c0-4-1.5-5.5-4-6V5.5c3.5.5 5.5 3 5.5 7.5z',
	ring: 'M9 2h6l2.5 3L12 9.5 6.5 5zM12 9a6.5 6.5 0 1 1-.01 0zM12 11.5a4 4 0 1 0 .01 0z',
	shirt: 'M8 3c1 2 7 2 8 0l6 3.5-2.5 5L17 10.5V21H7V10.5l-2.5 1L2 6.5z',
	leaf: 'M20 3c1 9-2 15-8.5 15-1.8 0-3.2-.5-4.3-1.3L4.5 21 3 19.8l3-4.4C2.5 8 10 3.5 20 3zM15.5 7.5c-3.5 1.5-6.2 4-8 7l.8.7c2.2-2.5 4.5-4.7 7.5-7z',
	ore: 'M7 5l6-2.5 6 3.5 3 7-4 7.5H6L2 14zM8.5 7.5L5 13.5l5-1.5zM13.5 5l-2.5 6 6-3z',
	rope: 'M12 3a9 9 0 1 1-.01 0zM12 5.2a6.8 6.8 0 1 0 .01 0zM12 7a5 5 0 1 1-.01 0zM12 9.2a2.8 2.8 0 1 0 .01 0z',
	mask: 'M2 7c3-1.5 6.5-1.5 10 0 3.5-1.5 7-1.5 10 0 0 6-2 10-5.5 10-2 0-3-2.5-4.5-2.5S9.5 17 7.5 17C4 17 2 13 2 7zM5 10c.5 2 4 2.5 5 .8C9 9.3 6.5 9 5 10zM19 10c-1.5-1-4-.7-5 .8 1 1.7 4.5 1.2 5-.8z',
	light: 'M4 8h9l3-3h4v14h-4l-3-3H4a2 2 0 0 1-2-2v-4a2 2 0 0 1 2-2zM6 10.5v3h4v-3z',
	rifle: 'M1 9h9l1-1.5h5V9h7v2h-7v1h-3.5l1 4.5h-2.6L9.5 12H7.5L5.5 17H1.5l1-5H1z',
	club: 'M18.5 2a3.4 3.4 0 0 1 2.7 5.6L10.5 16.6 7.4 13.5 16 2.9A3.4 3.4 0 0 1 18.5 2zM6.3 14.6l3.1 3.1-3.9 3.6-.8-.8-1.2 1.2-1.2-1.2 1.2-1.2-.8-.8z',
	bomb: 'M10 8a7 7 0 1 1-.01 0zM7 11.5A5 5 0 0 0 5 15h1.6a3.4 3.4 0 0 1 1.4-2.4zM12.5 5l2-2 3.2 3.2-2 2zM17.5 4.2c1-1.8 2.5-2.2 4.5-1.7l-.4 1.5c-1.4-.3-2.2-.1-2.8 1z',
	flame: 'M13 2c.5 4 5.5 6 5.5 12a6.5 6.5 0 0 1-13 0c0-3 1.5-4.5 2.5-6.5.8 1 1.3 1.8 1.5 3C11.5 8.5 12.5 5.5 13 2zM12 12.5c-1.5 2-2.5 3-2.5 4.7a2.5 2.5 0 0 0 5 0c0-1.7-1-2.7-2.5-4.7z',
	cuffs: 'M6.5 9a5 5 0 1 1-.01 0zM6.5 11.2a2.8 2.8 0 1 0 .01 0zM17.5 9a5 5 0 1 1-.01 0zM17.5 11.2a2.8 2.8 0 1 0 .01 0zM9 6.5h6V8h-1.5v1.5h-3V8H9z',
	binoculars: 'M5 4h5v3h4V4h5v3l3 9v4h-8v-7h-4v7H2v-4l3-9zM4.5 16v2H8v-2zM16 16v2h3.5v-2z',
	backpack: 'M9 2h6v2.4a6 6 0 0 1 4 5.6v10a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V10a6 6 0 0 1 4-5.6zM10.8 3.8v.3h2.4v-.3zM8.5 8.5V10h7V8.5zM8 13v6h8v-6zM11 13h2v2.2h-2zM2 12h2v7H2zM20 12h2v7h-2z',
	vest: 'M6 2h3.2c.6 2 5 2 5.6 0H18v5c0 2 1 3 2.5 4v11H13V10h-2v12H3.5V11C5 10 6 9 6 7zM5.5 15v1.6h3.8V15zM14.7 15v1.6h3.8V15z',
	smg: 'M2 7h15V5.5h2V7h3v3h-5l-.5 2H15l-1.2 7h-3l.9-7H9.5L8 17H4.5l1.4-7H2z',
	scatter: 'M1 14l4-4.5h6V8h12v1.8H13v1h10v1.8H11.5l-2 .4-2 4H6l.6-3.5-2.8 4z',
	sniper: 'M1 10.5h7V9h2V7H7V5h9v2h-3v2h1.5v1.5H23v1.8h-8.5l-1 1.2h-2l-1.5 4.5H7.5L8.7 14H5.5L3 17.5H1z',
	launcher: 'M2 7h15l5-2v9l-5-2h-5l-.8 7H8.4l.6-7H2zM4.5 9v1.2h9V9z',
	shock: 'M2 5h14v5h-4l-1 3H8.7L7 20H2.5l2-10H2zM18 4h4l-2 3.5h3L18.5 14l1-4H17z',
	chip: 'M12 2a10 10 0 1 1-.01 0zM12 7a5 5 0 1 0 .01 0zM11 3.2v2.4h2V3.2zM11 18.4v2.4h2v-2.4zM3.2 11v2h2.4v-2zM18.4 11v2h2.4v-2zM12 9.5l2.5 2.5-2.5 2.5L9.5 12z',
	gem: 'M6 3h12l4.5 6.5L12 22 1.5 9.5zM7.3 5.5L5.2 8.6h3.6l1-3.1zM14.2 5.5l1 3.1h3.6l-2.1-3.1zM5.6 11l4.3 5.4L8.7 11zM15.3 11l-1.2 5.4 4.3-5.4z',
	jar: 'M7 2h10v3H7zM6 6.5h12V20a2 2 0 0 1-2 2H8a2 2 0 0 1-2-2zM8.2 9v4c2.5-1.6 5 1.4 7.6-.2V9z',
	sprout: 'M11 22v-8C5.5 14 3 11 3 5.5c5 0 8 2 8.9 5.5C12.8 6 16 3 21.5 3 21.5 9.5 18.5 13 13.4 13v9z',
	pickaxe: 'M3 6.5C7 2.5 14 2 18.5 5.5 22 9.5 21.5 17 17.5 21c.8-4.5-.2-8-2.6-10.6L5.5 20 3.8 18.3l9.6-9.5C10.8 6.5 7.5 5.6 3 6.5z',
	press: 'M3 2h18v3h-7.5v5H19v3.5H5V10h5.5V5H3zM4 15.5h16V22H4zM8 17.7v2h8v-2z',
	loom: 'M2 2h3v20H2zM19 2h3v20h-3zM6.5 4h11v2h-11zM6.5 18h11v2h-11zM8 7.5h1.6v9H8zM11.2 7.5h1.6v9h-1.6zM14.4 7.5H16v9h-1.6z',
	ingot: 'M6.5 8h11L22 18H2zM8 10l-2.6 6h13.2L16 10zM9 12h6v2H9z',
	// Menu rows
	find: 'M10 2a8 8 0 1 1-.01 0zM10 4.8a5.2 5.2 0 1 0 .01 0zM15.2 17.2l2-2 5.3 5.3-2 2z',
	sort: 'M3 5h18v3H3zM3 10.5h12v3H3zM3 16h6v3H3z',
	take: 'M10 2h4v8h4l-6 6.5L6 10h4zM3 15h3v4h12v-4h3v7H3z',
	car: 'M6.5 5h11l2.5 5.5 2 1V18h-2.5v2h-3v-2h-9v2h-3v-2H2v-6.5l2-1zM8 7l-1.5 3.5h11L16 7zM6 13a1.3 1.3 0 1 0 .01 0zM18 13a1.3 1.3 0 1 0 .01 0z',
	person: 'M12 2a4.5 4.5 0 1 1-.01 0zM3.5 22c0-6 3-9.5 8.5-9.5s8.5 3.5 8.5 9.5z',
	people: 'M8 4a3.5 3.5 0 1 1-.01 0zM1.5 20c0-5 2.3-8 6.5-8s6.5 3 6.5 8zM16.5 5a3 3 0 1 1-.01 0zM16 20h6.5c0-4.5-2-7.3-6-7.3-.7 0-1.3.1-1.9.3 1 1.8 1.4 4.2 1.4 7z',
	home: 'M12 2.5L22.5 11H20v10.5h-5.5V15h-5v6.5H4V11H1.5z',
	shop: 'M3 3h18l1 6a3 3 0 0 1-2 2.8V21H4v-9.2A3 3 0 0 1 2 9zM6 13v5h6v-5zM14 13v8h4v-8z',
	gear: 'M10 2h4l.6 2.7 1.9.8L18.9 4l2.8 2.8-1.5 2.4.8 1.9L23.5 12v0l-2.5 1.9-.8 1.9 1.5 2.4-2.8 2.8-2.4-1.5-1.9.8L14 23h-4l-.6-2.7-1.9-.8L5.1 21l-2.8-2.8 1.5-2.4-.8-1.9L.5 12 3 10.1l.8-1.9L2.3 5.8 5.1 3l2.4 1.5 1.9-.8zM12 8a4 4 0 1 0 .01 0z',
	pin: 'M12 2a7 7 0 0 1 7 7c0 4.5-4 8.5-7 13-3-4.5-7-8.5-7-13a7 7 0 0 1 7-7zM12 6.2a2.8 2.8 0 1 0 .01 0z',
	star: 'M12 2l3 6.7 7.2.8-5.4 4.9 1.5 7.2L12 18l-6.3 3.6 1.5-7.2L1.8 9.5 9 8.7z',
	clock: 'M12 2a10 10 0 1 1-.01 0zM11 6v7l5 3 1-1.7-4-2.4V6z',
	lock: 'M7 10V7a5 5 0 0 1 10 0v3h1.5v12h-13V10zM9 10h6V7a3 3 0 0 0-6 0zM11 14v4h2v-4z',
	work: 'M9 3h6a2 2 0 0 1 2 2v2h3a2 2 0 0 1 2 2v4H2V9a2 2 0 0 1 2-2h3V5a2 2 0 0 1 2-2zM9.5 5.5V7h5V5.5zM2 14.5h8V17h4v-2.5h8V19a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2z',
	move: 'M12 1.5l4 4.5h-2.7v4.7H18V8l4.5 4-4.5 4v-2.7h-4.7V18H16l-4 4.5L8 18h2.7v-4.7H6V16l-4.5-4L6 8v2.7h4.7V6H8z',
	split: 'M3 4h7.5v7.5H3zM13.5 12.5H21V20h-7.5zM13.5 5.5h3.2a2.3 2.3 0 0 1 2.3 2.3V11h-2V7.8l-.3-.3h-3.2zM10.5 18.5H7.3A2.3 2.3 0 0 1 5 16.2V13h2v3.2l.3.3h3.2z',
	send: 'M3 10h10V5l8.5 7-8.5 7v-5H3z',
	trash: 'M9 2h6v2h6v2.5H3V4h6zM4.5 8h15l-1 14h-13zM8.5 10.5l.4 9h1.6l-.3-9zM13.8 10.5l-.3 9h1.6l.4-9z',
	plus: 'M10 3h4v7h7v4h-7v7h-4v-7H3v-4h7z',
	check: 'M9.5 20L2.5 13l2.8-2.8 4.2 4.2L18.7 5l2.8 2.8z',
	cross: 'M5 2.5l7 7 7-7L21.5 5l-7 7 7 7-2.5 2.5-7-7-7 7L2.5 19l7-7-7-7z',
	info: 'M10 3h4v4h-4zM10 9h4v12h-4z',
	alert: 'M10 3h4l-.6 11h-2.8zM10 17h4v4h-4z',
	left: 'M15.5 3L19 6.5 13.5 12l5.5 5.5-3.5 3.5-9-9z',
	right: 'M8.5 3L5 6.5l5.5 5.5L5 17.5 8.5 21l9-9z',
	// What benches work with and make
	rod: 'M3.2 22L1.6 20.6 17.8 3.2C19 1.9 21 2 21.5 3.6V13h-1.5V4.6zM19 14.2h3.5v2.8a2.8 2.8 0 0 1-5.3 1.2l1.3-.7a1.3 1.3 0 0 0 2.5-.5v-1.3h-2z',
	plank: 'M2 5h20v5.5H2zM4.5 7v1.5h6V7zM2 13h20v5.5H2zM12.5 15v1.5h7V15z',
	cloth: 'M5.5 3H21v5.3H5.5a2.65 2.65 0 0 1 0-5.3zM6 5.2v.9h15v-.9zM5.5 9.35H21v5.3H5.5a2.65 2.65 0 0 1 0-5.3zM6 11.55v.9h15v-.9zM5.5 15.7H21V21H5.5a2.65 2.65 0 0 1 0-5.3zM6 17.9v.9h15v-.9z',
	screws: 'M3 2h9v3.2H9.7V7.5H5.3V5.2H3zM5.3 9h4.4v2.2H5.3zM5.3 12.7h4.4v2.2H5.3zM5.3 16.4h4.4L7.5 21.5zM14 7h7v2.6h-2.3V19l-1.2 3-1.2-3V9.6H14z',
	spool: 'M4 2h13v3.2H4zM6 6.7h9v2.2H6zM6 10.4h9v2.2H6zM6 14.1h9v2.2H6zM4 17.8h13V21H4zM16.5 10.4H21V19h-2v-6.6h-2.5z',
	needle: 'M2.5 3h10v2.7h-10zM4.2 7.2h6.6v7.6H4.2zM2.5 16.3h10V19h-10zM18.2 2c1.2 0 2 1 2 2.6L18.8 22h-1.2L16.2 4.6c0-1.6.8-2.6 2-2.6zM17.6 4.3v2.9h1.2V4.3z',
	pan: 'M9 5a7 7 0 1 1-.01 0zM9 7.4a4.6 4.6 0 1 0 .01 0zM16.3 14.3l6.4 3.4-1.2 2.2-6.5-3.4z',
	roll: 'M2 9.5C2 6 6 3.8 12 3.8S22 6 22 9.5zM3 11h4.5c2-1.6 6-1.5 8 .5l3-1v4.2l-3-1c-2 2-6 2.1-8 .5H3zM2 16h20c0 2.6-2 4.2-4.5 4.2h-11C4 20.2 2 18.6 2 16z',
	salad: 'M2 12h20c0 4.5-3 8-7 8.9V22H9v-1.1C5 20 2 16.5 2 12zM3.8 10.5C3.3 7 5.8 4.4 9.3 5c.6 2 .4 4-.9 5.5zM10 10.5c-.6-4 1.5-7.5 5.2-8.5 1.9 3 1.4 6.5-1 8.5zM15.8 10.5c1.3-1.7 3.2-2.4 5.2-1.8l-.4 1.8z',
	glass: 'M13.2 1H18v2h-3.3L14 6h5l-1.5 16h-11L5 6h7zM7.3 8l.5 5h8.4l.5-5z',
	lantern: 'M8 6V5a4 4 0 0 1 8 0v1h-2V5a2 2 0 0 0-4 0v1zM6 7.2h12v2.5H6zM7.5 11h9v7.2h-9zM12 12c-1.5 1.5-2.1 2.3-2.1 3.3a2.1 2.1 0 0 0 4.2 0c0-1-.6-1.8-2.1-3.3zM6 19.5h12V22H6z',
	birdhouse: 'M12 1.5L22.5 9.6l-1.6 2L12 4.8l-8.9 6.8-1.6-2zM12 6.7l7 5.4V21h-5.7v2h-2.6v-2H5v-8.9zM12 10.4a2.6 2.6 0 1 0 .01 0zM11 16.7h2v1.6h-2z',
	boot: 'M7 2h8.5v9c1.5 2.3 6.5 2 6.5 7H7zM7 19.5h15V22H7zM9.2 4.4v2h4.1v-2z',
};

// What an item's name says it is: [words, glyph, drawing]. Without a drawing of its own, an item gets the
// one named like its glyph, if there is one. First match wins, so the narrow words come first.
const ITEM_WORDS = [
	[/ammo|bullet|shell|round|magazine|clip/, 'ammo'],
	[/scatter|shotgun/, 'scatter'],
	[/marksman|longrange|sniper/, 'sniper'],
	[/^compact_|smg/, 'smg'],
	[/launcher|^launch_/, 'launcher'],
	[/taser|^shock_/, 'shock'],
	[/rifle|carbine|^support_/, 'rifle'],
	[/flash_?bang|stun_?grenade/, 'bomb', 'flashbang'],
	[/pistol|gun|revolver|sidearm/, 'gun'],
	[/timber|plank/, 'plank'],
	[/cloth(?!e)|fabric/, 'cloth'],
	[/fixing|screw(?!driver)|\bnail/, 'screws'],
	[/wiring/, 'spool'],
	[/sewing/, 'needle'],
	[/frying|_pan$|^pan$/, 'pan'],
	[/fish_?roll/, 'roll'],
	[/salad/, 'salad'],
	[/orangeade/, 'glass'],
	[/lantern/, 'lantern'],
	[/bird_?house/, 'birdhouse'],
	[/boot/, 'boot'],
	[/machete/, 'knife', 'machete'],
	[/knife|blade|dagger/, 'knife'],
	[/molotov/, 'bomb', 'molotov'],
	[/sticky|explosive|\bc4\b/, 'bomb', 'charge'],
	[/bomb|grenade/, 'bomb'],
	[/golf/, 'club', 'golfclub'],
	[/^bat$|_bat$|baseball|baton|club/, 'club'],
	[/cuff/, 'cuffs'],
	[/binocular/, 'binoculars'],
	[/lock_?pick|picklock/, 'pick'],
	[/id_?card|licen[cs]e|passport|badge/, 'id'],
	[/card/, 'card'],
	[/fishing_?rod|^rod$/, 'fish', 'rod'],
	[/key/, 'key'],
	[/phone|tablet/, 'phone'],
	[/radio|walkie/, 'radio'],
	[/cola|soda/, 'water', 'cola'],
	[/water|juice|lemonade|drink/, 'water'],
	[/coffee|tea\b/, 'coffee'],
	[/beer|wine|whisk|vodka|rum\b|tequila|alcohol/, 'beer'],
	[/sandwich|toast/, 'bread', 'sandwich'],
	[/burger|taco|pizza|hot_?dog|meal|donut/, 'food'],
	[/bread/, 'bread'],
	[/apple|orange|lime|fruit|mango|banana/, 'fruit'],
	[/fish|shrimp|crab/, 'fish'],
	[/bandage|gauze|plaster/, 'bandage'],
	[/defib/, 'medkit', 'defib'],
	[/med_?kit|first_?aid|medic/, 'medkit'],
	[/pill|painkiller|aspirin|antibiotic/, 'pills'],
	[/toolbox|repair|toolkit/, 'toolbox'],
	[/hammer/, 'tool', 'hammer'],
	[/crowbar/, 'tool', 'crowbar'],
	[/wrench|tool|screwdriver|drill/, 'tool'],
	[/cash|money|bill|marked|dirty/, 'cash'],
	[/weed|leaf|seed|plant|cannabis/, 'leaf'],
	[/coke|cocaine|meth|powder|heroin/, 'bag', 'powder'],
	[/backpack|daypack|haulbag|rucksack/, 'backpack'],
	[/bag/, 'bag'],
	[/chip/, 'chip'],
	[/fern|moss|spore|sprout/, 'sprout'],
	[/dust/, 'jar'],
	[/gem|prism|crystal|glow_echo/, 'gem'],
	[/glow_press/, 'press'],
	[/loom/, 'loom'],
	[/pickaxe/, 'pickaxe'],
	[/note|paper|document|receipt|map|contract|ticket|flyer/, 'paper'],
	[/fuel|petrol|gas_?can|jerry/, 'fuel'],
	[/lighter|match/, 'flame'],
	[/cigar|smoke|joint/, 'smoke'],
	[/watch/, 'ring', 'watch'],
	[/ring|jewel|necklace|diamond|chain/, 'ring'],
	[/vest|armou?r/, 'vest'],
	[/shirt|jacket|clothes/, 'shirt'],
	[/ingot|(iron|copper|gold|silver)_?bar/, 'ingot'],
	[/ore|iron|steel|scrap|metal|gold|copper|stone/, 'ore'],
	[/rope|tape|wire|cable/, 'rope'],
	[/mask/, 'mask'],
	[/flash_?light|torch|lamp/, 'light'],
];

// Keep every authored icon name. Related items share a monochrome glyph.
const ART = {
	cola:'water', sandwich:'bread', defib:'medkit', hammer:'tool',
	crowbar:'tool', powder:'bag', watch:'clock', machete:'knife', golfclub:'club',
	molotov:'flame', charge:'bomb', flashbang:'bomb',
};

const KINDS = {
	food: ['food', 'bread', 'fruit', 'fish', 'roll', 'salad'],
	drink: ['water', 'coffee', 'beer', 'glass'],
	care: ['bandage', 'medkit', 'pills'],
	weapon: ['gun', 'rifle', 'knife', 'club', 'ammo', 'bomb', 'smg', 'scatter', 'sniper', 'launcher', 'shock', 'hammer', 'crowbar'],
	gear: ['rod', 'phone', 'radio', 'light', 'binoculars', 'tool', 'toolbox', 'pick', 'rope', 'cuffs', 'fuel', 'mask', 'shirt', 'vest', 'backpack', 'pickaxe', 'needle', 'pan', 'lantern'],
};

const itemWords = (name) => ITEM_WORDS.find(([words]) => words.test(String(name ?? '').toLowerCase())) ?? [];
const itemIcon = (name) => itemWords(name)[1] ?? 'parcel';

// Its drawing, or nothing: what we don't know stays a plain glyph.
const artwork = new Set([
  'water','cola','coffee','beer','bread','sandwich','food','fruit','fish','rod','phone',
  'id','card','key','cash','paper','flame','radio','pick','rope','bandage','medkit','defib',
  'pills','toolbox','tool','hammer','crowbar','leaf','bag','powder','ore','watch','cuffs',
  'binoculars','light','gun','rifle','ammo','knife','machete','club','golfclub','molotov',
  'charge','bomb','flashbang','backpack','vest','smg','scatter','sniper','launcher','shock',
  'chip','gem','jar','sprout','pickaxe','press','loom','ingot','mask',
  'plank','cloth','screws','spool','needle','pan','roll','salad','glass','lantern','birdhouse','boot',
]);
function itemArt(name) {
	const [, glyph, own] = itemWords(name);
	return own ?? (artwork.has(glyph) ? glyph : '');
}

// The kind a script gave it, when it is one of ours, else the one its picture belongs to.
function itemKind(item) {
	const given = String(item.kind ?? '');
	if (given === 'other' || Object.hasOwn(KINDS, given)) return given;
	const of = (picture) => Object.keys(KINDS).find((kind) => KINDS[kind].includes(picture));
	return of(itemArt(item.name)) ?? of(itemIcon(item.name)) ?? 'other';
}

function shape(tag, props) {
	const el = document.createElementNS('http://www.w3.org/2000/svg', tag);
	for (const [key, value] of Object.entries(props)) el.setAttribute(key, String(value));
	return el;
}

function icon(name) {
	const svg = shape('svg', { viewBox: '0 0 24 24', 'aria-hidden': 'true', class: 'icon' });
	svg.append(shape('path', { 'fill-rule': 'evenodd', d: ICONS[Object.hasOwn(ICONS, name) ? name : 'parcel'] }));
	return svg;
}

function art(name) { return icon(ART[name] || name); }
