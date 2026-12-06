import tkinter as tk
from tkinter import ttk, filedialog, messagebox
from PIL import Image, ImageTk, ImageGrab, ImageOps, ImageDraw
import serial
from serial.tools import list_ports
import threading, time, zlib, queue

STATES = ['INIT','NORMAL','LEFT LANE DEPARTURE','RIGHT LANE DEPARTURE','COLLISION CAUTION','CRITICAL COLLISION','FAULT','UNKNOWN']
FLAGS = [('Frame active',7),('Frame complete',6),('Lane departure',5),('Critical collision',4),('Collision caution',3),('Left departure',2),('Right departure',1),('Command error',0)]

class App:
    def __init__(self, root):
        self.root=root; root.title('ADAS Lite | Physical FPGA dashboard'); root.geometry('1100x780'); root.minsize(880,650)
        self.image=None; self.photos=[]; self.busy=False; self.events=queue.Queue()
        self.port=tk.StringVar(); self.threshold=tk.IntVar(value=180); self.distance=tk.StringVar(value='300'); self.roi=tk.StringVar(value='Bottom third')
        self.state=tk.StringVar(value='NO HARDWARE RESULT'); self.note=tk.StringVar(value='Connect Shrike Lite, select a COM port and load an image.'); self.details=tk.StringVar(value='—'); self.est=tk.StringVar(value='—')
        style=ttk.Style(); style.theme_use('clam'); style.configure('Title.TLabel',font=('Segoe UI',22,'bold')); style.configure('State.TLabel',font=('Segoe UI',19,'bold')); style.configure('TButton',padding=7)
        main=ttk.Frame(root,padding=18); main.pack(fill='both',expand=True)
        ttk.Label(main,text='ADAS Lite | FPGA control',style='Title.TLabel').pack(anchor='w'); ttk.Label(main,text='Renesas SLG47910 • RP2040 • 160 × 120 grayscale • 500 kHz SPI').pack(anchor='w',pady=(0,12))
        bar=ttk.Frame(main);bar.pack(fill='x'); ttk.Label(bar,text='Serial port').pack(side='left'); self.ports=ttk.Combobox(bar,textvariable=self.port,width=13,state='readonly'); self.ports.pack(side='left',padx=6); ttk.Button(bar,text='Refresh',command=self.refresh).pack(side='left'); ttk.Button(bar,text='Upload image',command=self.open_image).pack(side='left',padx=6); ttk.Button(bar,text='Paste image',command=self.paste).pack(side='left'); self.run=ttk.Button(bar,text='Process on FPGA',command=self.process); self.run.pack(side='right')
        controls=ttk.Frame(main);controls.pack(fill='x',pady=12); ttk.Label(controls,text='ROI').pack(side='left'); roi=ttk.Combobox(controls,textvariable=self.roi,values=['Reference ROI (scaled)','Bottom third','Full image'],state='readonly',width=24);roi.pack(side='left',padx=6);roi.bind('<<ComboboxSelected>>',lambda e:self.preview()); ttk.Label(controls,text='Threshold').pack(side='left',padx=(15,4)); spin=ttk.Spinbox(controls,from_=0,to=255,textvariable=self.threshold,width=6,command=self.preview);spin.pack(side='left');spin.bind('<Return>',lambda e:self.preview());spin.bind('<FocusOut>',lambda e:self.preview());ttk.Label(controls,text='Simulated distance (cm)').pack(side='left',padx=(15,4));ttk.Spinbox(controls,from_=0,to=1023,textvariable=self.distance,width=7).pack(side='left')
        previews=ttk.Frame(main);previews.pack(fill='x');self.panels=[]
        for i,title in enumerate(['Original / ROI','FPGA input • grayscale','Host preview • threshold mask']):
            frame=ttk.LabelFrame(previews,text=title,padding=6);frame.grid(row=0,column=i,sticky='nsew',padx=4);previews.columnconfigure(i,weight=1);label=ttk.Label(frame,text='No image',anchor='center');label.pack(fill='both',expand=True);self.panels.append(label)
        result=ttk.LabelFrame(main,text='Actual FPGA response',padding=12);result.pack(fill='both',expand=True,pady=12); self.state_label=ttk.Label(result,textvariable=self.state,style='State.TLabel');self.state_label.pack(anchor='w');ttk.Label(result,textvariable=self.details,justify='left').pack(anchor='w',pady=8)
        flags=ttk.Frame(result);flags.pack(fill='x');self.flag_labels={}
        for i,(name,bit) in enumerate(FLAGS):
            label=ttk.Label(flags,text=name+': —');label.grid(row=i//4,column=i%4,sticky='w',padx=(0,20),pady=3);self.flag_labels[bit]=label
        ttk.Separator(result).pack(fill='x',pady=8);ttk.Label(result,text='Host-side geometry estimate (not FPGA telemetry)',font=('Segoe UI',10,'bold')).pack(anchor='w');ttk.Label(result,textvariable=self.est,wraplength=1000).pack(anchor='w',pady=5);ttk.Label(main,textvariable=self.note,wraplength=1000).pack(anchor='w');self.refresh();root.after(100,self.poll)
    def refresh(self):
        ports=[p.device for p in list_ports.comports()];self.ports['values']=ports
        if self.port.get() not in ports:self.port.set('COM13' if 'COM13' in ports else (ports[0] if ports else ''))
    def open_image(self):
        if self.busy:return
        p=filedialog.askopenfilename(filetypes=[('Images','*.jpg *.jpeg *.png *.bmp *.webp *.tif *.tiff'),('All files','*.*')]);
        if p:self.load(p)
    def load(self,p):
        try:
            with Image.open(p) as im:self.image=ImageOps.exif_transpose(im).convert('RGB')
            self.clear_result();self.preview()
        except Exception as e:messagebox.showerror('Image error',str(e))
    def paste(self):
        if self.busy:return
        try:
            im=ImageGrab.grabclipboard()
            if isinstance(im,Image.Image):self.image=im.convert('RGB');self.clear_result();self.preview()
            elif isinstance(im,list) and im:self.load(im[0])
            else:messagebox.showinfo('Clipboard','Copy an image or image file first.')
        except Exception as e:messagebox.showerror('Clipboard',str(e))
    def prepared(self):
        w,h=self.image.size; mode=self.roi.get()
        if mode.startswith('Reference'):box=(round(w*334/1280),round(h*474/720),round(w*881/1280),round(h*566/720))
        elif mode=='Bottom third':box=(0,round(h*2/3),w,h)
        else:box=(0,0,w,h)
        if box[2]<=box[0] or box[3]<=box[1]:raise ValueError('Image too small for selected crop')
        gray=self.image.crop(box).convert('L').resize((160,120),Image.Resampling.BILINEAR)
        return gray,box
    def clear_result(self):
        self.state.set('NO HARDWARE RESULT');self.state_label.configure(foreground='#555555');self.details.set('—');self.est.set('—')
        for name,bit in FLAGS:self.flag_labels[bit].configure(text=name+': —',foreground='#555555')
    def preview(self):
        if self.image is None:return
        try:
            t=self.threshold.get();assert 0<=t<=255
            gray,box=self.prepared();orig=self.image.copy();draw=ImageDraw.Draw(orig);draw.rectangle((box[0],box[1],box[2]-1,box[3]-1),outline='#ffcc00',width=max(1,orig.width//200));mask=gray.point(lambda x:255 if x>=t else 0);self.photos=[]
            for i,img in enumerate([orig,gray,mask]):
                img=ImageOps.contain(img,(310,190),Image.Resampling.NEAREST if i else Image.Resampling.LANCZOS);photo=ImageTk.PhotoImage(img);self.photos.append(photo);self.panels[i].configure(image=photo,text='')
        except (ValueError,AssertionError,tk.TclError):pass
    def process(self):
        if self.busy:return
        try:
            if self.image is None:raise ValueError('Load or paste a road image first.')
            if not self.port.get():raise ValueError('Select the board COM port.')
            t=self.threshold.get();d=int(self.distance.get());assert 0<=t<=255 and 0<=d<=1023,'Threshold 0–255; distance 0–1023 cm.'
            gray,_=self.prepared();data=gray.tobytes();assert len(data)==19200
        except Exception as e:messagebox.showerror('Input',str(e));return
        self.clear_result();self.preview();self.busy=True;self.run.configure(state='disabled');self.note.set('Connecting and transferring image to physical FPGA…')
        threading.Thread(target=self.worker,args=(self.port.get(),t,d,data),daemon=True).start()
    @staticmethod
    def wait_line(s,prefix,seconds):
        end=time.monotonic()+seconds
        while time.monotonic()<end:
            line=s.readline().decode('ascii',errors='replace').strip()
            if line.startswith('ERR '):raise RuntimeError(line)
            if line.startswith(prefix):return line
        raise TimeoutError('No '+prefix+' reply. Close Arduino Serial Monitor; verify GUI firmware and COM port.')
    def worker(self,port,t,d,data):
        try:
            start=time.monotonic()
            with serial.Serial(port,115200,timeout=.25,write_timeout=5) as s:
                time.sleep(.5);s.reset_input_buffer();s.write(b'PING\n');self.wait_line(s,'READY ADAS_GUI_V1',20)
                s.write(f'FRAME {t} {d} {zlib.crc32(data):08X}\n'.encode());self.wait_line(s,'SEND 19200',5)
                s.write(data);s.flush();parts=self.wait_line(s,'RESULT ',15).split()
                if len(parts)!=5:raise RuntimeError('Invalid FPGA result packet')
                status,fsm,us,count=int(parts[1],16),int(parts[2],16),int(parts[3]),int(parts[4]);assert count==19200 and 0<=status<=255 and 0<=fsm<=255
            self.events.put(('ok',status,fsm,us,count,t,d,data,time.monotonic()-start))
        except Exception as e:self.events.put(('error',str(e)))
    def poll(self):
        try:
            while True:
                item=self.events.get_nowait();self.busy=False;self.run.configure(state='normal')
                if item[0]=='error':self.note.set('Communication failed: '+item[1]);self.state.set('NO VERIFIED RESULT');messagebox.showerror('FPGA connection',item[1]);continue
                _,status,fsm,us,count,t,d,data,elapsed=item;state=STATES[fsm&7];self.state.set(state);self.state_label.configure(foreground='#18794e' if state=='NORMAL' else '#b45309' if state in ('COLLISION CAUTION','LEFT LANE DEPARTURE','RIGHT LANE DEPARTURE') else '#b91c1c')
                self.details.set(f'FSM: 0x{fsm:02X}   |   Status: 0x{status:02X}   |   State bits: {fsm&7:03b}\nLane valid: {"YES" if fsm&128 else "NO"}   |   Range valid: {"YES" if fsm&64 else "NO"}   |   Error latched: {"YES" if fsm&32 else "NO"}\nSPI transfer: {us/1000:.3f} ms   |   MCU pixels sent: {count:,}   |   Threshold: {t}   |   Simulated range: {d} cm')
                for name,bit in FLAGS:self.flag_labels[bit].configure(text=f'{name}: {"YES" if status&(1<<bit) else "NO"}',foreground='#b45309' if status&(1<<bit) and bit not in (6,) else '#18794e' if status&(1<<bit) else '#555555')
                xs=[x for x,b in enumerate(data[-160:]) if b>=t];self.est.set(f'Final scanline bright pixels: {len(xs)}. First / last: {xs[0]} / {xs[-1]} px; midpoint: {(xs[0]+xs[-1])//2} px; offset: {(xs[0]+xs[-1])//2-80:+d} px.' if 2<=len(xs)<=32 and xs[-1]-xs[0]>=20 else f'Final scanline bright pixels: {len(xs)}; does not satisfy the lane count/width criteria for a midpoint estimate.');self.note.set(f'Hardware response received in {elapsed:.2f} s (includes USB connection). Prototype only; not a road safety system.')
        except queue.Empty:pass
        self.root.after(100,self.poll)

if __name__=='__main__':
    root=tk.Tk();App(root);root.mainloop()
