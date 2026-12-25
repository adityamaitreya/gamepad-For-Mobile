# Controls reference

The layout matches an Xbox controller, so when a game says "press RB", press RB here.

```
 [ LT ] [ LB ]          laptop name          [ RB ] [ RT ]

                 [L3] (Select)(Guide)(Start) [R3]     (Y)
   ( left )                                        (X)   (B)
   ( stick)       D-pad            ( right )          (A)
                                   ( stick )
```

## Triggers: LT and RT

LT (left trigger, far left) and RT (right trigger, far right) respond to how far
you slide, like the triggers on a real controller.

| What you do | What the game gets |
| --- | --- |
| Tap or hold without sliding | 60% press |
| Slide **down** while holding | Harder, up to 100% |
| Slide **up** while holding | Softer, down to 0% |
| Lift your finger | 0%, released |

- The slide is measured from where your finger lands, so you can touch anywhere on
  the button.
- Full press is a slide of a bit less than the button's height. Your finger can
  leave the button while sliding.
- The blue fill shows how hard you are pressing.
- To ease off fully, start from the middle or lower part of the button, since there
  is little room above it.

| Trigger | Racing | Shooter | Other games |
| --- | --- | --- | --- |
| **LT** | Brake and reverse. Slide up to brake gently, down to brake hard | Aim | Block, lock on |
| **RT** | Accelerate. Slide up for less throttle, down for full speed | Shoot | Heavy attack, sprint |

If a game needs a full press to react, slide down, or lower the trigger threshold or
dead zone in the game's settings.

## Bumpers: LB and RB

LB (left bumper, next to LT) and RB (right bumper, next to RT) are on/off buttons.
Sliding on them does nothing.

| Bumper | Racing | Shooter | Other games |
| --- | --- | --- | --- |
| **LB** | Shift down, look left | Throw grenade, ability | Previous tab or item |
| **RB** | Shift up, look right | Throw grenade, ability | Next tab or item |

LT, LB, RB and RT can all be held together, along with any other control.

## Joysticks

Drag from the centre. The further you drag, the faster you move or turn.

| Game type | Left joystick | Right joystick |
| --- | --- | --- |
| Racing | **Steer left and right** | Look around the car. It normally doesn't steer |
| Shooter, adventure | Walk and run | Move the camera, aim |
| Football | Move the player | Skill moves |
| Menus | Move the selection | Scroll, in some games |

**L3** and **R3** stand for clicking the left and right joystick on a real controller.
L3 is often sprint. R3 is often melee, lock on or centre the camera.

## D-pad

Tap or hold an arrow. Press between two arrows, or roll your thumb, for a diagonal.

| Game type | Often used for |
| --- | --- |
| Menus | Move up, down, left and right |
| Shooter, adventure | Switch weapon, pick an item |
| Retro, 2D, fighting | Move the character |
| Racing | Steer in some older or simple games, change options in others |

## A, B, X and Y

Tap or hold. Your thumb can slide from one to the next without lifting.

| Button | Most games | Racing games (varies a lot) |
| --- | --- | --- |
| **A** | Jump, OK in menus | Handbrake, nitro |
| **B** | Back, cancel, crouch, dodge | Shift gear, look back |
| **X** | Reload, pick up, light attack | Shift gear, handbrake |
| **Y** | Switch weapon, heavy attack | Change camera, reset the car |

## Select, Guide, Start and the laptop name

| Control | Often used for |
| --- | --- |
| **Select** (two squares) | Map, scoreboard. Also called Back or View |
| **Guide** (gamepad) | Opens the Steam overlay, if you use Steam |
| **Start** (three lines) | Pause, menu |
| **Laptop name** (top) | Opens the app's own menu: edit the layout or disconnect. Not sent to the game |

These are common uses. Each game chooses its own, so check its controls menu.

## Quick guide: driving

| To do this | Use this |
| --- | --- |
| Steer | Left joystick, left and right |
| Accelerate | Hold RT. Slide down for full speed |
| Brake or reverse | Hold LT. Slide down to brake harder |
| Look around | Right joystick |
| Pause | Start |

## Two or more players

1. Install the app on each phone and pair each one with the laptop.
2. Open the app on every phone and keep it on screen.
3. Each phone is its own controller. Games usually number players in the order the
   phones connected, or ask each player to press a button to join.

## Change the layout

Tap the laptop name at the top and choose **Edit layout**. Before connecting, use
**Edit button layout** on the first screen.

| To do this | Do this |
| --- | --- |
| Move a control | Drag it |
| Resize a control | Tap it, then use the slider (60% to 200%) or pinch anywhere with two fingers |
| Reach a control behind the panel | Tap the arrow on the panel to move it to the other edge |
| Start again | **Reset all**, then **Save** |
| Keep the changes | **Save** |

- A, B, X and Y move and resize together, and so does the whole D-pad.
- A red outline means two controls overlap, or one covers the laptop name. You can
  still save, but touches on the shared area go to only one of them.
- A bigger LT or RT needs a longer slide to reach 100%.
- Each phone keeps its own layout. The laptop and the game don't notice any change.

## If steering or other controls don't work in a browser game

1. Steer with the **left joystick**, not the right one or the D-pad.
2. Connect the gamepad, reload the page, then press **A** once. Browsers hide
   controllers until a button is pressed.
3. Look for a controller or gamepad option in the game. Some browser games only
   support a keyboard.

Chrome on Linux doesn't recognise the phone as a standard Xbox-style gamepad. It goes
by an ID that the phone's Bluetooth sends, which the app can't change. In Chrome:

| Control | What can happen |
| --- | --- |
| Left joystick | Reaches the page, but a game that accepts only standard gamepads ignores it |
| D-pad | Arrives as axes 6 and 7, not as the buttons games usually expect |
| LT, RT | A light tap can read as not pressed, so slide down for a full press |

## If controls let go when three fingers are down

Many phones use a three-finger swipe for screenshots. On a Realme RMX2001 (Android 11)
the phone takes over as soon as three fingers are down and one of them moves, and the
game sees everything released. Turn the three-finger screenshot gesture off in the
phone's settings while you play. It is usually under gestures or screenshots.

## Numbers for emulators and manual mapping

Numbers are as SDL2 reports them on Linux. Button codes are the Linux input names.

| Control | SDL2 number | Linux code |
| --- | --- | --- |
| A | button 0 | `BTN_SOUTH` |
| B | button 1 | `BTN_EAST` |
| X | button 2 | `BTN_X` |
| Y | button 3 | `BTN_Y` |
| LB | button 4 | `BTN_TL` |
| RB | button 5 | `BTN_TR` |
| Select | button 6 | `BTN_SELECT` |
| Start | button 7 | `BTN_START` |
| Guide | button 8 | `BTN_MODE` |
| L3 | button 9 | `BTN_THUMBL` |
| R3 | button 10 | `BTN_THUMBR` |
| Left stick | axes 0 and 1 | `ABS_X`, `ABS_Y` |
| LT | axis 2 | `ABS_Z` |
| Right stick | axes 3 and 4 | `ABS_RX`, `ABS_RY` |
| RT | axis 5 | `ABS_RZ` |
| D-pad | hat 0 | `ABS_HAT0X`, `ABS_HAT0Y` |
