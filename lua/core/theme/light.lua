-- LIGHT MODE palette , used instead of dark.lua in light mode (a white terminal
-- background , see switch.lua). same keys as dark.lua , so every
-- highlight keeps its role: each name here is the darker , readable-on-white
-- version of the dark mode color with that name (ex. `white` is the operator color ,
-- which is near black here). change these freely , dark mode never reads this file.
return {
  white = '#3c4048',
  grey = '#857c96',

  light_yellow = '#a86400',
  yellow = '#9a7400',

  light_orange = '#c25e10',
  strong_orange = '#b54f00',

  lighter_red = '#b8436d',
  light_red = '#c0306a',
  vibrant_red = '#d41a4c',
  danger_red = '#c8102e',

  pink = '#c2398f',
  lightest_pink = '#5a2a55',
  lighter_pink = '#a84d92',
  light_pink = '#a8209a',
  strong_pink = '#c4169f',
  vibrant_pink = '#d4147a',

  light_purple = '#4c5bd4',
  strong_purple = '#6b3fd4',

  lighter_blue = '#1f7fae',
  light_blue = '#0080ad',
  strong_blue = '#1e66f5',
  turqouise = '#00876f',
  teal = '#1a8a5f',
}
