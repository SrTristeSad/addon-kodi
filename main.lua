local names={'thor','loki','skadi'}
local counts={{5,6,6,6,9},{5,6,8,6,6},{5,6,8,5,10}}
local labels={'Parado','Andando','Correndo','Pulando','Morrendo'}
local fps={5,9,13,10,8}
local actors={}
local id,state,t,x,z,h,v=1,1,0,500,420,0,0
local paused=false
local rate=1
local function reset(i)
 id=i or id; state,t,x,z,h,v=1,0,500,420,0,0
end
local function change(s)
 if state~=s then state=s;t=0 end
end
function love.load()
 love.window.setMode(1000,600,{resizable=true,minwidth=640,minheight=400})
 love.window.setTitle('Deuses - Laboratorio de animacao')
 for i,name in ipairs(names) do
  local path='assets/'..name..'.png'
  if love.filesystem.getInfo(path) then
   local img=love.graphics.newImage(path)
   local a={image=img,quads={}}
   for row,n in ipairs(counts[i]) do
    a.quads[row]={}
    for col=1,n do
     a.quads[row][col]=love.graphics.newQuad((col-1)*320,(row-1)*320,320,320,img:getDimensions())
    end
   end
   actors[i]=a
  end
 end
end
local facing=1
function love.update(dt)
 if paused then return end
 dt=math.min(dt,0.05)*rate
 t=t+dt
 if state==5 then return end
 local k=love.keyboard.isDown
 local dx=(k('right','d') and 1 or 0)-(k('left','a') and 1 or 0)
 local dy=(k('down','s') and 1 or 0)-(k('up','w') and 1 or 0)
 local moving=dx~=0 or dy~=0
 local run=k('lshift','rshift')
 local speed=run and 290 or 150
 if dx~=0 then facing=dx end
 if dx~=0 and dy~=0 then dx=dx*.707;dy=dy*.707 end
 local w,ht=love.graphics.getDimensions()
 x=math.max(85,math.min(w-85,x+dx*speed*dt))
 z=math.max(ht*.54,math.min(ht-65,z+dy*speed*.55*dt))
 if state==4 then
  h=h+v*dt;v=v-950*dt
  if h<=0 then h,v=0,0;change(moving and (run and 3 or 2) or 1) end
 else change(moving and (run and 3 or 2) or 1) end
end
function love.keypressed(key)
 local n=tonumber(key)
 if n and n>=1 and n<=3 then reset(n)
 elseif key=='r' then reset()
 elseif key=='space' and state~=4 and state~=5 then change(4);h=1;v=410
 elseif key=='k' then change(5);h,v=0,0
 elseif key=='p' then paused=not paused
 elseif key=='-' then rate=math.max(.25,rate-.25)
 elseif key=='=' then rate=math.min(2,rate+.25)
 elseif key=='escape' then love.event.quit() end
end
function love.draw()
 local g=love.graphics
 local w,ht=g.getDimensions()
 g.clear(.09,.12,.18)
 g.setColor(.17,.22,.27);g.rectangle('fill',0,ht*.48,w,ht*.52)
 g.setColor(.25,.31,.35)
 for j=0,5 do local y=ht*.48+j*(ht*.52/5);g.line(0,y,w,y) end
 for j=-8,8 do g.line(w/2+j*45,ht*.48,w/2+j*140,ht) end
 g.setColor(0,0,0,.35);g.ellipse('fill',x,z,45,10)
 g.setColor(1,1,1)
 local n=counts[id][state]
 local frame=math.floor(t*fps[state])+1
 if state==5 or state==4 then frame=math.min(n,frame) else frame=(frame-1)%n+1 end
 local a=actors[id]
 if a then g.draw(a.image,a.quads[state][frame],x,z-h,0,facing*.85,.85,160,300)
 else g.print('Falta assets/'..names[id]..'.png',x-85,z-80) end
 g.setColor(.85,.92,1)
 g.print('1 Thor  |  2 Loki  |  3 Skadi',20,20)
 g.print('WASD / Setas: andar   Shift: correr   Espaco: pular   K: morrer   R: reiniciar',20,42)
 g.print('P: pausar   - / =: velocidade   Esc: sair',20,64)
 g.print(names[id]:upper()..' | '..labels[state]..' | Quadro '..frame..'/'..n..' | '..rate..'x'..(paused and ' | PAUSADO' or ''),20,100)
end
