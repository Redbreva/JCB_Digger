# args: out.png width height   golden-hour sky for the title page; the horizon is the bottom edge, the sun low on the right
import sys,numpy as np
from PIL import Image
out,W,H=sys.argv[1],int(sys.argv[2]),int(sys.argv[3])
def vn(X,Y,seed):
    q=np.random.default_rng(seed).random((512,512));xi=np.floor(X).astype(int);yi=np.floor(Y).astype(int);u=X-xi;v=Y-yi;u=u*u*u*(u*(u*6-15)+10);v=v*v*v*(v*(v*6-15)+10)
    g=lambda i,j:q[(yi+j)%512,(xi+i)%512];return (g(0,0)*(1-u)+g(1,0)*u)*(1-v)+(g(0,1)*(1-u)+g(1,1)*u)*v
def fbm(X,Y,seed,o=7):
    s=0;a=.5
    for k in range(o):s=s+a*vn(X*2**k+k*13.7,Y*2**k+k*7.1,seed+k);a*=.5
    return s/(1-.5**o)
def ss(a,b,x):t=np.clip((x-a)/(b-a),0,1);return t*t*(3-2*t)
def lin(c):c=np.array(c,np.float32)/255;return np.where(c<=.04045,c/12.92,((c+.055)/1.055)**2.4)
y,x=np.mgrid[0:H,0:W].astype(np.float32);h=1-(y+.5)/H;u=x/W                       # h: 0 at the horizon, 1 at the top
S=[(0,(255,214,160)),(.10,(255,196,142)),(.28,(226,190,178)),(.52,(120,174,212)),(1,(34,98,176))];col=np.zeros((H,W,3),np.float32)
for (p,c),(q,d) in zip(S,S[1:]):
    t=ss(p,q,h)[...,None];m=((h>=p)&(h<=q))[...,None];col=np.where(m,lin(c)*(1-t)+lin(d)*t,col)
asp=W/H;sx,sy=.79,.10;r=np.hypot((u-sx)*asp,h-sy);col+=lin((255,190,110))*(.9*np.exp(-r*4.2))[...,None]+lin((255,236,200))*(2.4*np.exp(-(r/.055)**2))[...,None]
persp=1/(h*1.15+.16);X=(u-.5)*asp*persp*1.25+20;Y=persp*2.3+9
def dens(X,Y):return ss(.50,.74,fbm(X+.5*fbm(X*.9,Y*.9,50,4),Y*1.5,3)+.05*ss(.1,.6,h)-.03)
D=dens(X,Y);dx,dy=(sx-u),(sy-h);n=np.hypot(dx,dy)+.05;Dl=dens(X+dx/n*.10,Y+.13)
lit=np.clip(.52+(D-Dl)*1.5,0,1)[...,None];cl=lin((132,128,166))*(1-lit)+lin((255,226,190))*lit*1.25;cl+=lin((255,170,90))*(.7*np.exp(-r*3))[...,None]
A=(D*ss(.0,.10,h)*.94)[...,None];col=col*(1-A)+cl*A;hz=np.exp(-h*16)[...,None]*.6;col=col*(1-hz)+lin((255,214,168))*hz
col=np.clip(col,0,None);col=np.where(col>.75,.75+.25*(1-np.exp(-(col-.75)/.25)),col);s=np.where(col<=.0031308,col*12.92,1.055*col**(1/2.4)-.055)
s=np.clip(s+(np.random.default_rng(1).random(s.shape)-.5)/255,0,1);Image.fromarray(np.round(s*255).astype(np.uint8)).save(out);print("sky",W,H)
