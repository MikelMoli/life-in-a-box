#!/usr/bin/env python3
"""Quick world-generation preview without opening Godot.

A NumPy replica of scripts/world/world_generator.gd, useful to tune the
terrain/climate/biome parameters in config/default_config.json and look at
the result as a PNG. It uses its own Perlin noise, so maps will not match
Godot's FastNoiseLite exactly for the same seed, but the biome distribution
and overall look are representative.

Usage:
    pip install numpy pillow
    python tools/preview_world.py config/default_config.json [seed] [out.png]
"""
import json, sys, heapq, math
import numpy as np
from PIL import Image
cfg = json.load(open(sys.argv[1]))
seed = int(sys.argv[2]) if len(sys.argv) > 2 else cfg['world']['seed']
out = sys.argv[3] if len(sys.argv) > 3 else 'preview.png'
W = cfg['world']['width']; H = cfg['world']['height']
T = cfg['world']['terrain']; C = cfg['world']['climate']; R = cfg['world']['biome_rules']; WD = cfg['wind']
rng = np.random.default_rng(seed)

def perlin(shape, freq, s):
    r = np.random.default_rng(s)
    h, w = shape
    gx = int(w*freq)+2; gy = int(h*freq)+2
    ang = r.random((gy+1, gx+1))*2*np.pi
    G = np.stack([np.cos(ang), np.sin(ang)], -1)
    ys, xs = np.mgrid[0:h, 0:w]
    fx = xs*freq; fy = ys*freq
    x0 = fx.astype(int); y0 = fy.astype(int)
    tx = fx-x0; ty = fy-y0
    def dot(ix, iy, dx, dy):
        g = G[iy, ix]; return g[...,0]*dx + g[...,1]*dy
    f = lambda t: t*t*t*(t*(t*6-15)+10)
    n00 = dot(x0, y0, tx, ty); n10 = dot(x0+1, y0, tx-1, ty)
    n01 = dot(x0, y0+1, tx, ty-1); n11 = dot(x0+1, y0+1, tx-1, ty-1)
    u = f(tx); v = f(ty)
    return ((n00*(1-u)+n10*u)*(1-v) + (n01*(1-u)+n11*u)*v) * 1.4

def fbm(freq, octaves, s, lac=2.0, gain=0.5):
    tot = np.zeros((H, W)); amp = 1; norm = 0
    for o in range(octaves):
        tot += perlin((H, W), freq*lac**o, s+o)*amp; norm += amp; amp *= gain
    return tot/norm

sea = T['sea_level']
raw = fbm(T['noise_frequency'], T['noise_octaves'], seed)
a = ((raw-raw.min())/(raw.max()-raw.min()))**T['height_exponent']
ys, xs = np.mgrid[0:H, 0:W]
edge = np.minimum(np.minimum(xs, W-1-xs), np.minimum(ys, H-1-ys))/(min(W, H)*0.5)
f = 1-np.clip(edge/T['edge_falloff_width'], 0, 1)
alt = np.clip(a - T['edge_falloff_strength']*f*f, 0, 1)

# priority flood
N8 = [(-1,-1),(0,-1),(1,-1),(-1,0),(1,0),(-1,1),(0,1),(1,1)]
filled = alt.astype(float).copy(); closed = np.zeros((H,W),bool); recv = -np.ones((H,W,2),int); order=[]
hp=[]
for y in range(H):
    for x in range(W):
        if x in (0,W-1) or y in (0,H-1):
            closed[y,x]=True; heapq.heappush(hp,(alt[y,x],y,x))
while hp:
    v,y,x = heapq.heappop(hp); order.append((y,x))
    for dx,dy in N8:
        nx,ny=x+dx,y+dy
        if 0<=nx<W and 0<=ny<H and not closed[ny,nx]:
            closed[ny,nx]=True; filled[ny,nx]=max(alt[ny,nx], filled[y,x]+1e-6); recv[ny,nx]=(y,x)
            heapq.heappush(hp,(filled[ny,nx],ny,nx))

am = np.maximum(alt, sea)
gy_, gx_ = np.gradient(am)
pre = np.array([math.cos(math.radians(WD['prevailing_direction_deg'])), math.sin(math.radians(WD['prevailing_direction_deg']))])
wx = pre[0]-gx_*WD['terrain_deflection']; wy = pre[1]-gy_*WD['terrain_deflection']
dotpg = pre[0]*gx_+pre[1]*gy_
speed = WD['base_speed']*np.clip(1-np.maximum(dotpg,0)*WD['uphill_slowdown']+np.maximum(alt-sea,0)*WD['altitude_speedup'],0.2,2.5)
ln = np.hypot(wx,wy)+1e-9; wx=wx/ln*speed; wy=wy/ln*speed
def blur(a):
    p=np.pad(a,1,mode='edge'); return sum(p[1+dy:H+1+dy,1+dx:W+1+dx] for dy in (-1,0,1) for dx in (-1,0,1))/9
for _ in range(WD['smoothing_passes']): wx=blur(wx); wy=blur(wy)

pnoise = fbm(0.015,3,seed+101)
precip = np.ones((H,W))
steps=C['precipitation_trace_steps']; sl=C['precipitation_trace_step_tiles']
for y in range(H):
    for x in range(W):
        if alt[y,x]<sea: continue
        d=np.array([wx[y,x],wy[y,x]]); d/= (np.linalg.norm(d)+1e-9)
        oc=0; mx=alt[y,x]
        for k in range(1,steps+1):
            px=int(round(x-d[0]*k*sl)); py=int(round(y-d[1]*k*sl))
            if not(0<=px<W and 0<=py<H) or alt[py,px]<sea:
                oc=1-(k-1)/steps; break
            mx=max(mx,alt[py,px])
        sh=max(mx-alt[y,x],0); up=max(d[0]*gx_[y,x]+d[1]*gy_[y,x],0)
        precip[y,x]=np.clip(C['precipitation_base']+oc*C['precipitation_ocean_weight']+pnoise[y,x]*C['precipitation_noise_weight']+up*C['precipitation_upslope_weight']-sh*C['rain_shadow_weight'],0,1)

acc=np.zeros((H,W))
for (y,x) in reversed(order):
    if alt[y,x]<sea: continue
    acc[y,x]+=precip[y,x]; ry,rx=recv[y,x]
    if ry>=0: acc[ry,rx]+=acc[y,x]
land = alt>=sea
lake = land & (filled-alt>cfg['world']['rivers']['lake_min_depth'])
river = land & ~lake & (acc>=cfg['world']['rivers']['flow_threshold'])
extra = river.copy()
for y, x in zip(*np.nonzero(river)):
    ry, rx = recv[y, x]
    if ry >= 0 and rx != x and ry != y and land[y, rx] and not lake[y, rx]:
        extra[y, rx] = True
river = extra
water = ~land|lake|river
from collections import deque
dist=-np.ones((H,W),int); q=deque()
for y,x in zip(*np.nonzero(water)): dist[y,x]=0; q.append((y,x))
while q:
    y,x=q.popleft()
    for dx,dy in ((0,-1),(-1,0),(1,0),(0,1)):
        nx,ny=x+dx,y+dy
        if 0<=nx<W and 0<=ny<H and dist[ny,nx]==-1: dist[ny,nx]=dist[y,x]+1; q.append((ny,nx))
lat = C['latitude_north']+(C['latitude_south']-C['latitude_north'])*ys/(H-1)
tsea = C['equator_temperature_c']-(C['equator_temperature_c']-C['pole_temperature_c'])*np.abs(lat)/90
elev = np.maximum(alt-sea,0)/(1-sea)*T['max_elevation_m']
temp = tsea - C['lapse_rate_c_per_km']*elev/1000 + fbm(0.02,2,seed+202)*C['temperature_noise_c']
hum = np.clip(precip*C['humidity_precipitation_weight']+np.exp(-dist/C['humidity_water_spread'])*C['humidity_water_weight'],0,1)
keys=list(cfg['biomes'].keys())
B=np.zeros((H,W),int)
def touches(y,x):
    for dx,dy in N8:
        nx,ny=x+dx,y+dy
        if not(0<=nx<W and 0<=ny<H) or alt[ny,nx]<sea: return True
    return False
for y in range(H):
    for x in range(W):
        a_=alt[y,x]; t=temp[y,x]; h=hum[y,x]
        if a_<sea: b='deep_water' if a_<sea-T['shallow_water_band'] else 'shallow_water'
        elif lake[y,x]: b='shallow_water'
        elif river[y,x]: b='river'
        elif a_>=T['mountain_level']: b='snow' if t<R['snow_temperature_c'] else 'rock'
        elif t<R['snow_temperature_c']: b='snow'
        elif t<R['tundra_temperature_c']: b='tundra'
        elif a_-sea<T['beach_band'] and touches(y,x): b='beach'
        elif h>=R['swamp_humidity'] and t>=R['swamp_min_temperature_c'] and a_-sea<R['swamp_max_height_above_sea']: b='swamp'
        elif t>=R['hot_temperature_c']: b='desert' if h<R['desert_humidity_hot'] else ('jungle' if h>=R['jungle_humidity'] else 'grassland')
        else: b='desert' if h<R['desert_humidity_temperate'] else ('forest' if h>=R['forest_humidity'] else 'grassland')
        B[y,x]=keys.index(b)
cols=[tuple(int(cfg['biomes'][k]['color'][i:i+2],16) for i in (1,3,5)) for k in keys]
img=np.array(cols,dtype=np.uint8)[B]
Image.fromarray(img).resize((W*3,H*3),Image.NEAREST).save(out)
tot=W*H
print('seed',seed)
for i,k in enumerate(keys): print(f"{k:14s} {100*(B==i).sum()/tot:5.1f}%")
print('temp range land', temp[land].min().round(1), temp[land].max().round(1), 'hum land mean', hum[land].mean().round(2))
