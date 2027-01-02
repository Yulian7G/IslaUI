import os
base=os.path.join(os.path.dirname(os.path.abspath(__file__)),'iconos')
def put(sub,name,body,view=64,defs='',caja=None):
    d=os.path.join(base,sub); os.makedirs(d,exist_ok=True)
    open(os.path.join(d,name+'.svg'),'w').write(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{caja or f'0 0 {view} {view}'}" width="{view}" height="{view}">{defs}{body}</svg>\n')
# la forma de los iconos de Apple (esquina continua) y el filo de luz, iguales para todos
def forma(x,y,w):
    r=0.28*w
    a,b,c,d,e,f,g=(k*r for k in (1.52866495,1.08849296,0.86840694,0.63149379,0.07491139,0.37282383,0.16905956))
    X,Y=x+w,y+w
    n=lambda *v:" ".join("%.3f"%i for i in v)
    return ("M"+n(x+a,y)+"L"+n(X-a,y)+"C"+n(X-b,y,X-c,y,X-d,y+e)+"C"+n(X-f,y+g,X-g,y+f,X-e,y+d)+"C"+n(X,y+c,X,y+b,X,y+a)
        +"L"+n(X,Y-a)+"C"+n(X,Y-b,X,Y-c,X-e,Y-d)+"C"+n(X-g,Y-f,X-f,Y-g,X-d,Y-e)+"C"+n(X-c,Y,X-b,Y,X-a,Y)
        +"L"+n(x+a,Y)+"C"+n(x+b,Y,x+c,Y,x+d,Y-e)+"C"+n(x+f,Y-g,x+g,Y-f,x+e,Y-d)+"C"+n(x,Y-c,x,Y-b,x,Y-a)
        +"L"+n(x,y+a)+"C"+n(x,y+b,x,y+c,x+e,y+d)+"C"+n(x+g,y+f,x+f,y+g,x+d,y+e)+"C"+n(x+c,y,x+b,y,x+a,y)+"Z")
def brillo(x,y,w,q='"'):
    s=w*0.014
    def grad(i,paradas):
        return "<linearGradient id=Q%sQ x1=Q0Q y1=Q0Q x2=Q0Q y2=Q1Q>%s</linearGradient>"%(i,"".join(
            "<stop offset=Q%sQ stop-color=Q#ffffffQ stop-opacity=Q%sQ/>"%p for p in paradas))
    t=("<defs>"+grad("islaLuz",((0,.16),(.5,0)))+grad("islaFilo",((0,.62),(.4,.10),(.7,.06),(1,.34)))+"</defs>"
       "<path d=Q%sQ fill=Qurl(#islaLuz)Q/><path d=Q%sQ fill=QnoneQ stroke=Qurl(#islaFilo)Q stroke-width=Q%.3fQ/>"%(forma(x,y,w),forma(x+s/2,y+s/2,w-s),s))
    return t.replace("Q",q)
# --- carpetas de color ---
FD='<defs><linearGradient id="b" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#58AEEA"/><stop offset="1" stop-color="#3C93D9"/></linearGradient><linearGradient id="f" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#96D4FB"/><stop offset="1" stop-color="#69B9F1"/></linearGradient></defs>'
FOLDER=('<path d="M5 15.5C5 13 7 11 9.5 11H23c1.2 0 2.1.4 2.9 1.2L29 15h25.5C57 15 59 17 59 19.5V49c0 2.5-2 4.5-4.5 4.5h-45C7 53.5 5 51.5 5 49z" fill="url(#b)"/>'
        '<rect x="5" y="20" width="54" height="33.5" rx="4.2" fill="url(#f)"/>'
        '<rect x="6" y="20.6" width="52" height="1" rx=".5" fill="#ffffff" fill-opacity=".6"/>')
g=lambda d:f'<g fill="none" stroke="#2C7BBF" stroke-opacity=".62" stroke-width="2.3" stroke-linecap="round" stroke-linejoin="round" transform="translate(32 38)">{d}</g>'
glyph={
 'folder':'',
 'folder-download':'<path d="M0-9V6M-6 1L0 7L6 1M-8 11H8"/>',
 'folder-documents':'<path d="M-7-10H3L8-5V10H-7ZM-3 0H4M-3 5H4"/>',
 'folder-pictures':'<rect x="-11" y="-9" width="22" height="18" rx="3"/><path d="M-10 6L-3-1L2 4L5 1L10 6"/><circle cx="4" cy="-4" r="1.5"/>',
 'folder-videos':'<rect x="-11" y="-9" width="22" height="18" rx="3"/><path d="M-3-4L5 0L-3 4Z"/>',
 'folder-music':'<path d="M-4 7V-7L8-10V4"/><circle cx="-7" cy="7" r="3"/><circle cx="5" cy="4" r="3"/>',
 'user-home':'<path d="M-11-1L0-10L11-1M-8-3V10H8V-3"/>',
 'user-desktop':'<rect x="-11" y="-9" width="22" height="15" rx="2.5"/><path d="M-5 11H5M0 6V11"/>',
 'folder-templates':'<path d="M-9 9H9L-9-9ZM-4 4H0L-4 0Z"/>',
 'folder-publicshare':'<circle cx="-4" cy="-4" r="4"/><path d="M-11 9q1-8 7-8t7 8"/><circle cx="6" cy="-2" r="3"/><path d="M7 3q4 1 5 6"/>',
 'folder-projects':'<rect x="-10" y="-5" width="20" height="14" rx="3"/><path d="M-4-5V-9H4V-5"/>',
}
alias={'folder-download':['folder-downloads'],'folder-documents':['folder-text'],'folder-pictures':['folder-images'],'folder-videos':['folder-video'],
       'folder-music':['folder-sound'],'user-home':['folder-home','folder-user-home'],'user-desktop':['folder-desktop'],'folder-templates':['folder-template'],'folder-publicshare':['folder-public']}
for n,d in glyph.items():
    for name in [n]+alias.get(n,[])+(['inode-directory'] if n=='folder' else []):
        put('places/scalable',name,FOLDER+(g(d) if d else ''),defs=FD)
# --- simbólicos (toman el color del texto) ---
CSS='<style id="current-color-scheme" type="text/css">.ColorScheme-Text{color:#e8e8ec}</style>'
# colores de los cuadritos de la barra lateral (arriba, abajo)
BLUE=('#5aa8ff','#1e6fe8'); CYAN=('#52cdf0','#1a9bd0'); TEAL=('#40d3bd','#14a393'); GRAY=('#a7adb8','#6c737f')
SLATE=('#8b9bb0','#55657c'); PINK=('#ff7a9c','#e83e6b'); PURPLE=('#b08cff','#7351e8'); ORANGE=('#ffc04d','#ef9309')
GREEN=('#62d67a','#24a94a'); RED=('#ff7369','#e23b30')
TILE={'user-home':BLUE,'user-desktop':TEAL,'folder-documents':SLATE,'folder-download':GREEN,'folder-music':PINK,
      'folder-pictures':CYAN,'folder-videos':PURPLE,'user-trash':GRAY,'network-workgroup':BLUE,'folder':ORANGE,
      'drive-harddisk':GRAY,'document-open-recent':PURPLE}
def sym(sub,names,d):
    for n in names.split():
        if sub=='places/symbolic':
            # símbolo de línea en azul, sin cuadrito
            put(sub,n,f'<g fill="none" stroke="#0a84ff" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round">{d}</g>',22)
        else:
            put(sub,n,f'<g class="ColorScheme-Text" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round">{d}</g>',22,CSS)
P='places/symbolic'; A='actions/symbolic'
sym(P,'user-home folder-home go-home','<path d="M3 10.5L11 3.5L19 10.5M5 9V18.5H17V9"/>')
sym(P,'user-desktop folder-desktop','<rect x="2.5" y="4" width="17" height="11.5" rx="2.5"/><path d="M7.5 18.5H14.5M11 15.5V18.5"/>')
sym(P,'folder-documents folder-text','<path d="M5.5 3H13L17 7V19H5.5ZM8.5 11H14M8.5 14.5H14"/>')
sym(P,'folder-download folder-downloads','<circle cx="11" cy="11" r="8.5"/><path d="M11 6.5V15M7.5 11.5L11 15L14.5 11.5"/>')
sym(P,'folder-music folder-sound','<path d="M8 16V5.5L17.5 3.5V14"/><circle cx="6" cy="16" r="2.2"/><circle cx="15.5" cy="14" r="2.2"/>')
sym(P,'folder-pictures folder-images','<rect x="2.5" y="4" width="17" height="14" rx="3"/><path d="M3.5 16L8.5 10.5L12.5 15L15 12.5L19 16"/><circle cx="14.5" cy="8.5" r="1.3"/>')
sym(P,'folder-videos folder-video','<rect x="2.5" y="4" width="17" height="14" rx="3"/><path d="M9 8L14.5 11L9 14Z"/>')
sym(P,'user-trash user-trash-full trash-empty','<path d="M4 6H18M8.5 6V3.5H13.5V6M5.5 6L6.5 18.5H15.5L16.5 6M9 9V15.5M13 9V15.5"/>')
sym(P,'network-workgroup folder-network network-server','<circle cx="11" cy="11" r="8.5"/><ellipse cx="11" cy="11" rx="4" ry="8.5"/><path d="M2.5 11H19.5"/>')
sym(P,'folder inode-directory folder-recent folder-open-recent','<path d="M2.5 6q0-2 2-2H8.5l2 2.5H17.5q2 0 2 2V16q0 2-2 2H4.5q-2 0-2-2Z"/>')
sym(P,'drive-harddisk drive-harddisk-root','<rect x="3" y="5" width="16" height="12" rx="3"/><path d="M6.5 13.5H7M10 13.5H15.5"/>')
sym(P,'document-open-recent','<path d="M5 3H13L17 7V19H5ZM11 9V13L14 14.5"/>')
sym(A,'go-previous','<path d="M13.5 4.5L7 11L13.5 17.5"/>')
sym(A,'go-next','<path d="M8.5 4.5L15 11L8.5 17.5"/>')
sym(A,'go-up','<path d="M4.5 13.5L11 7L17.5 13.5"/>')
sym(A,'edit-find search','<circle cx="9.5" cy="9.5" r="6"/><path d="M14 14L19 19"/>')
sym(A,'application-menu open-menu-symbolic','<path d="M4 6H18M4 11H18M4 16H18"/>')
sym(A,'view-split-left-right view-right-new view-left-new','<rect x="2.5" y="4" width="17" height="14" rx="3"/><path d="M11 4V18"/>')
sym(A,'view-list-icons view-grid','<rect x="3.5" y="3.5" width="6" height="6" rx="1.8"/><rect x="12.5" y="3.5" width="6" height="6" rx="1.8"/><rect x="3.5" y="12.5" width="6" height="6" rx="1.8"/><rect x="12.5" y="12.5" width="6" height="6" rx="1.8"/>')
sym(A,'view-list-details view-list-tree','<path d="M8 6H19M8 11H19M8 16H19M3.5 6H4M3.5 11H4M3.5 16H4"/>')
sym(A,'view-list-text view-file-columns','<rect x="2.5" y="4" width="17" height="14" rx="3"/><path d="M8.5 4V18M13.5 4V18"/>')
sym(A,'tab-close window-close','<path d="M7 7L15 15M15 7L7 15"/>')
sym(A,'list-add tab-new','<path d="M11 4.5V17.5M4.5 11H17.5"/>')

# --- mosaicos de Preferencias: color + glifo blanco, como los de la app propia ---
import shutil
INDIGO=('#8f8cff','#5551d8'); SUNSET=('#ff9d8a','#8f5cf6')
def circle(x,y,r): return f'<circle cx="{x}" cy="{y}" r="{r}"/>'
def rect(x,y,w,h,r=2): return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}"/>'
def path(d): return f'<path d="{d}"/>'
SLIDERS=path('M3 6H9M13 6H19M3 11H13M17 11H19M3 16H6M10 16H19')+circle(11,6,2)+circle(15,11,2)+circle(8,16,2)
SCREEN=rect(2.5,4,17,11.5,2.5)+path('M7.5 18.5H14.5M11 15.5V18.5')
WINDOWS=rect(3,7,13,12,2.5)+path('M7 4H16.5Q19 4 19 6.5V15M3 11H16')
GRID=rect(3.5,3.5,6,6,1.5)+rect(12.5,3.5,6,6,1.5)+rect(3.5,12.5,6,6,1.5)+rect(12.5,12.5,6,6,1.5)
MOUSE=rect(6,2.5,10,17,5)+path('M11 6V9.5')
KEYBOARD=rect(2,5.5,18,11,2.5)+path('M5.5 9H6M9 9H9.5M12.5 9H13M16 9H16.5M7 13H15')
PALETTE=path('M11 2.8C5.800 2.800 2.800 6.500 2.800 11C2.800 16 6.500 19.200 11 19.200C13 19.200 13.200 17.700 12.500 16.700C11.800 15.500 12.300 14 14 14H16.500C18.300 14 19.200 12.800 19.200 11C19.200 6.300 15.800 2.800 11 2.800Z')+circle(7,10,.8)+circle(9.5,6.8,.8)+circle(13.8,6.8,.8)
BELL=path('M5 15V10a6 6 0 0 1 12 0V15L18.500 16.500H3.500ZM9 19H13')
SPEAKER=path('M3 8.500H6L10.500 4.500V17.500L6 13.500H3ZM13.500 8Q15.500 11 13.500 14M16.500 5.500Q20 11 16.500 16.500')
GLOBE=circle(11,11,8.5)+'<ellipse cx="11" cy="11" rx="4" ry="8.5"/>'+path('M2.5 11H19.5')
WIFI=path('M2.500 8.500Q11 1 19.500 8.500M5.500 12Q11 7.200 16.500 12M8.500 15.300Q11 13.300 13.500 15.300')+circle(11,18,.7)
USER=circle(11,7.5,3.8)+path('M4 19q1-6.5 7-6.5t7 6.5')
TOUCH=path('M9 11V4.500a1.700 1.700 0 0 1 3.400 0V10l4.200 1q1.800.5 1.500 2.300L17 19.500H10L5.500 13.500q1.300-1.800 3.500 0')
CHIP=rect(5.5,5.5,11,11,2.5)+path('M9 2.5V5M13 2.5V5M9 17V19.5M13 17V19.5M2.5 9H5M2.5 13H5M17 9H19.5M17 13H19.5')
PREFS={
 'preferences-desktop':(GRAY,SLIDERS),
 'preferences-desktop-mouse input-mouse':(GRAY,MOUSE),
 'preferences-desktop-touchpad':(GRAY,rect(3,4,16,14,3)+path('M3 14H19M11 14V18')),
 'preferences-desktop-keyboard input-keyboard-virtual':(GRAY,KEYBOARD),
 'preferences-desktop-keyboard-shortcut':(SLATE,KEYBOARD),
 'preferences-desktop-touchscreen preferences-desktop-gestures-touch':(TEAL,TOUCH),
 'preferences-desktop-tablet':(SLATE,rect(3,3,16,16,3)+path('M8 14L14.5 7.5L15.5 8.5L9 15H8Z')),
 'preferences-desktop-gaming':(PURPLE,rect(2,6.5,18,10,5)+path('M6.5 9.5V13.5M4.5 11.5H8.5')+circle(14.5,10,.8)+circle(16.5,13,.8)),
 'preferences-desktop-sound preferences-system-sound':(PINK,SPEAKER),
 'preferences-desktop-display preferences-desktop-display-randr':(BLUE,SCREEN),
 'preferences-desktop-accessibility':(BLUE,circle(11,4.5,1.8)+path('M4 8.500L11 9.500L18 8.500M11 9.500V13L8 19M11 13L14 19')),
 'preferences-system-bluetooth':(BLUE,path('M6.500 7L15.500 15L11 19V3L15.500 7L6.500 15')),
 'preferences-system-disks':(GRAY,rect(3,5,16,12,3)+path('M6.5 13.5H7M10 13.5H15.5')),
 'preferences-desktop-thunderbolt':(CYAN,path('M12.500 2.500L5.500 12.500H10.500L9 19.500L16.500 9H11.500Z')),
 'preferences-devices-printer':(GRAY,path('M6.500 8V3H15.500V8M6.500 15.500H3.500V8H18.500V15.500H15.500')+rect(6.5,12.5,9,6.5,1)),
 'preferences-desktop-peripherals':(GRAY,CHIP),
 'preferences-system-network preferences-system-network-connection':(BLUE,WIFI),
 'preferences-system-network-proxy':(TEAL,GLOBE),
 'preferences-online-accounts':(CYAN,GLOBE),
 'preferences-security':(SLATE,path('M11 2.500L18 5.500V11q-1 6-7 8.500Q5 17 4 11V5.500ZM8 11L10.200 13.200L14.500 9')),
 'preferences-security-firewall':(ORANGE,rect(3,4,16,14,2)+path('M3 8.700H19M3 13.400H19M11 4V8.700M7 8.700V13.400M15 8.700V13.400M11 13.400V18')),
 'preferences-desktop-theme-global preferences-desktop-color':(SUNSET,PALETTE),
 'preferences-desktop-theme-applications':(PURPLE,GRID),
 'preferences-desktop-plasma-theme':(PURPLE,rect(3,3.5,16,15,3)+path('M3 14H19')),
 'preferences-desktop-theme-windowdecorations':(INDIGO,rect(2.5,4,17,14,3)+path('M2.5 8.5H19.5M5.5 6.3H5.6M8 6.3H8.1')),
 'preferences-desktop-icons':(INDIGO,circle(7,7,3.5)+rect(12,3.5,7,7,1.5)+path('M7 12.500L11 19H3ZM15.500 12V19M12 15.500H19')),
 'preferences-desktop-cursors':(SLATE,path('M6 3L17 12.500H12L14.500 18.500L11.500 19.500L9.500 13.500L6 17Z')),
 'preferences-desktop-font':(SLATE,path('M4 18L11 4L18 18M6.800 13H15.200')),
 'preferences-desktop-wallpaper':(CYAN,rect(2.5,4,17,14,3)+path('M3.5 16L8.5 10.5L12.5 15L15 12.5L19 16')+circle(14.5,8.5,1.3)),
 'preferences-system-splash':(ORANGE,path('M11 2.500L13.200 8.800L19.500 11L13.200 13.200L11 19.500L8.800 13.200L2.500 11L8.800 8.800Z')),
 'preferences-desktop-effects preferences-desktop-animations':(INDIGO,path('M9 3L10.800 9.200L17 11L10.800 12.800L9 19L7.200 12.800L1 11L7.200 9.200ZM17 3V7M15 5H19')),
 'preferences-system-windows preferences-system-windows-actions':(BLUE,WINDOWS),
 'preferences-system-tabbox':(BLUE,rect(2.5,6,7,10,1.5)+rect(12.5,6,7,10,1.5)),
 'preferences-desktop-virtual':(TEAL,GRID),
 'preferences-desktop-gestures-screenedges':(SLATE,path('M3 8V5q0-2 2-2H8M14 3H17q2 0 2 2V8M19 14V17q0 2-2 2H14M8 19H5q-2 0-2-2V14')),
 'preferences-desktop-activities':(ORANGE,path('M11 3L19 7L11 11L3 7ZM3 11.500L11 15.500L19 11.500M3 15.500L11 19.500L19 15.500')),
 'preferences-desktop-search preferences-desktop-baloo plasma-search':(GRAY,circle(9.5,9.5,6)+path('M14 14L19 19')),
 'preferences-desktop-notification-bell':(RED,BELL),
 'preferences-desktop-user preferences-system-users':(BLUE,USER),
 'preferences-desktop-user-password preferences-system-login':(GRAY,rect(4.5,9.5,13,10,2.5)+path('M7.5 9.5V7a3.5 3.5 0 0 1 7 0V9.5')),
 'preferences-desktop-locale':(BLUE,GLOBE),
 'preferences-system-time':(ORANGE,circle(11,11,8.5)+path('M11 6V11L14.5 13')),
 'preferences-system-power-management':(GREEN,rect(2,7,16,9,2.5)+path('M20 10V13M5 10V13M8 10V13M11 10V13')),
 'preferences-desktop-default-applications':(TEAL,GRID),
 'preferences-desktop-filetype-association':(SLATE,path('M5.500 3H13L17 7V19H5.500ZM8.500 11H14M8.500 14.500H14')),
 'preferences-desktop-feedback':(GREEN,path('M3 5q0-2 2-2H17q2 0 2 2V13q0 2-2 2H10L5.500 19V15H5q-2 0-2-2Z')),
 'preferences-desktop-multimedia':(PINK,path('M8 16V5.5L17.5 3.5V14')+circle(6,16,2.2)+circle(15.5,14,2.2)),
 'preferences-system':(GRAY,circle(11,11,3)+circle(11,11,7)+path('M11 2V4M11 18V20M2 11H4M18 11H20M4.6 4.6L6 6M16 16L17.4 17.4M17.4 4.6L16 6M6 16L4.6 17.4')),
 'redshift-status-on lighttable':(ORANGE,path('M17.500 14A8 8 0 0 1 8 4.500A7.500 7.500 0 1 0 17.500 14Z')),
 'ktip':(GRAY,circle(11,11,8.5)+path('M11 10V15.5M11 6.8V7')),
 'tools-check-spelling':(GREEN,path('M3.500 12L8.500 17L18.500 5.500')),
}
# Discover: acciones (nombres propios que pone el estilo) y categorías (solo las variantes de línea)
def sym_names(n): return ' '.join(x+'-symbolic' for x in n.split())
PREFS.update({
 'isla-instalado':(GREEN,path('M8 6H19M8 11H19M8 16H19M3.5 6H4M3.5 11H4M3.5 16H4')),
 'isla-actualizar':(BLUE,path('M11 17V5M6 10L11 5L16 10M5 19H17')),
 'isla-ajustes':(GRAY,SLIDERS),
 'isla-acerca':(GRAY,circle(11,11,8.5)+path('M11 10V15.5M11 6.8V7')),
 sym_names('applications-all applications'):(INDIGO,GRID),
 sym_names('applications-science applications-education-science'):(TEAL,path('M8.5 3H13.5M9.5 3V8.5L4.5 17q-.8 2 1.5 2H16q2.300 0 1.500-2L12.500 8.500V3M7 14H15')),
 sym_names('applications-development'):(SLATE,path('M8 6L3 11L8 16M14 6L19 11L14 16')),
 sym_names('applications-education applications-education-mathematics'):(ORANGE,path('M11 4L20 8.500L11 13L2 8.500ZM6 11V16q5 3.500 10 0V11M20 8.500V14')),
 sym_names('applications-graphics'):(SUNSET,PALETTE),
 sym_names('applications-internet'):(BLUE,GLOBE),
 sym_names('applications-games'):(PURPLE,rect(2,6.5,18,10,5)+path('M6.5 9.5V13.5M4.5 11.5H8.5')+circle(14.5,10,.8)+circle(16.5,13,.8)),
 sym_names('applications-multimedia'):(PINK,SCREEN+path('M9 7L14 9.800L9 12.500Z')),
 sym_names('applications-office'):(CYAN,path('M5.500 3H13L17 7V19H5.500ZM8.500 11H14M8.500 14.500H14')),
 sym_names('applications-system'):(GRAY,circle(11,11,3)+circle(11,11,7)+path('M11 2V4M11 18V20M2 11H4M18 11H20M4.6 4.6L6 6M16 16L17.4 17.4M17.4 4.6L16 6M6 16L4.6 17.4')),
 sym_names('applications-utilities'):(SLATE,rect(3,7,16,11,2.5)+path('M8 7V5q0-1.500 1.500-1.500h3q1.500 0 1.500 1.500V7M3 12H19')),
 sym_names('applications-other'):(GRAY,circle(5,11,1)+circle(11,11,1)+circle(17,11,1)),
 sym_names('plasma'):(INDIGO,rect(3,3.5,16,15,3)+path('M3 14H19')),
})
# --- aplicaciones de KDE (cada una con su nombre corto y el de org.kde) ---
NEGRO=('#3a3a3e','#111113'); MARINO=('#4a6cff','#2338a8'); CAFE=('#c79a6b','#8a5f38'); LIMA=('#9be15d','#3aa53a')
def fill(x): return f'<g fill="#ffffff" stroke="none">{x}</g>'
DOC=path('M5.5 3H13L17 7V19H5.5ZM13 3V7H17')
FOLDER_G=path('M3 6q0-2 2-2H9l2 2.5H17q2 0 2 2V16q0 2-2 2H5q-2 0-2-2ZM3 10H19')
CAL=rect(3,4.5,16,14,3)+path('M3 9H19M7.5 2.5V6M14.5 2.5V6M7 12.5H7.1M11 12.5H11.1M15 12.5H15.1M7 15.5H7.1M11 15.5H11.1')
MAIL=rect(2.5,4.5,17,13,3)+path('M3.5 6.5L11 12L18.5 6.5')
MAGNIFIER=circle(9.5,9.5,6)+path('M14 14L19 19')
CAMERA=path('M2.5 8q0-2 2-2H7L8.500 4H13.500L15 6H17.500q2 0 2 2V16q0 2-2 2H4.500q-2 0-2-2Z')+circle(11,11.800,3.400)
PLAY=circle(11,11,8.5)+fill(path('M9 7.500L15 11L9 14.500Z'))
BRUSH=path('M18.500 3.500L9.500 12.500L11.500 14.500ZM8.500 13.500q-3 0-3 3q0 2-2.500 2.500q5 1.500 7-1q1.200-1.800-.500-3.500Z')
CHART=path('M3 4V18H19M5.500 13.500L9 9L12 12.500L18 5.500')
INFO=circle(11,11,8.5)+path('M11 10V15.5M11 6.8V7')
CLOUD=path('M6.500 17a4 4 0 0 1-.500-8a5.500 5.500 0 0 1 10.500 1a3.600 3.600 0 0 1-.500 7Z')
KEY=circle(7.500,14.500,4)+path('M10.500 11.500L18.500 3.500M15 7L17.500 9.500M12.500 9.500L14.500 11.500')
MIC=rect(8,2.500,6,11,3)+path('M4.500 10.500q0 6.500 6.500 6.500t6.500-6.500M11 17V19.500')
CALC=rect(4,2.500,14,17,3)+path('M7 6.500H15M7.500 11H7.600M11 11H11.100M14.500 11H14.600M7.500 15H7.600M11 15H11.100M14.500 15H14.600')
CHAT=path('M3 6q0-2.500 2.500-2.500h11q2.500 0 2.500 2.500v6q0 2.500-2.500 2.500H10L5.500 18.500v-4q-2.500 0-2.500-2.500Z')
DOWN=path('M11 3V13M6.500 9L11 13.500L15.500 9M4 18.500H18')
APPS_KDE={
 'org.kde.dolphin system-file-manager':(BLUE,FOLDER_G),
 'utilities-terminal org.kde.konsole konsole':(NEGRO,path('M4.500 6L9.500 11L4.500 16M11.500 16.500H17.500')),
 'org.kde.yakuake yakuake':(NEGRO,path('M3 4H19M5.500 8.500L9.500 12L5.500 15.500M11.500 16H16.500')),
 'kate org.kde.kate':(INDIGO,path('M14.500 3.500L18.500 7.500L8.500 17.500L3.500 18.500L4.500 13.500ZM12.500 5.500L16.500 9.500')),
 'kwrite org.kde.kwrite':(CYAN,DOC+path('M8 11H14M8 14.500H12')),
 'okular org.kde.okular':(ORANGE,circle(7,13,3.5)+circle(15,13,3.5)+path('M10.500 13q.500-1 1 0M3.500 13L5 6M18.500 13L17 6')),
 'gwenview org.kde.gwenview':(TEAL,rect(3,4,16,14,3)+circle(8,9,1.500)+path('M4 16.500L9.500 12L13 15L15.500 13L18.500 15.500')),
 'spectacle org.kde.spectacle':(PURPLE,path('M3 8V5q0-2 2-2H8M14 3H17q2 0 2 2V8M19 14V17q0 2-2 2H14M8 19H5q-2 0-2-2V14')+circle(11,11,3.2)),
 'ark org.kde.ark':(CAFE,rect(3,4,16,4.500,1.500)+path('M4.500 8.500V18H17.500V8.500M9 12H13')),
 'accessories-calculator org.kde.kcalc kcalc org.kde.kalk':(GRAY,CALC),
 'plasmadiscover org.kde.discover':(MARINO,path('M5 7.500H17L18 18.500H4ZM8 9.500V6a3 3 0 0 1 6 0V9.500')),
 'utilities-system-monitor org.kde.plasma-systemmonitor':(GREEN,rect(2.500,3.500,17,15,3)+path('M4.500 12H7.500L9.500 7.500L12.500 15L14.500 11H17.500')),
 'hwinfo org.kde.kinfocenter kinfocenter':(SLATE,INFO),
 'elisa org.kde.elisa':(PINK,path('M8 16V5.5L17.5 3.5V14')+circle(6,16,2.2)+circle(15.5,14,2.2)),
 'haruna org.kde.haruna':(SUNSET,PLAY),
 'dragonplayer org.kde.dragonplayer':(PURPLE,rect(2.5,4,17,14,3)+fill(path('M9 8L14.500 11L9 14Z'))),
 'kamoso org.kde.kamoso':(RED,CAMERA),
 'kolourpaint org.kde.kolourpaint':(SUNSET,BRUSH),
 'krita org.kde.krita calligrakrita':(PINK,BRUSH),
 'kdenlive org.kde.kdenlive':(MARINO,rect(3,8,16,11,2)+path('M3 8L4.500 3.500L19 6.500L18.500 8M8 4.500L11 8M13 5.500L16 8')),
 'digikam org.kde.digikam':(TEAL,CAMERA),
 'kmail org.kde.kmail2':(BLUE,MAIL),
 'kontact org.kde.kontact':(INDIGO,rect(5,3,13,16,3)+circle(11.500,9,2.500)+path('M8 15.500q.500-3 3.500-3t3.500 3M3 7H7M3 11H7M3 15H7')),
 'korganizer org.kde.korganizer org.kde.merkuro.calendar org.kde.merkuro':(RED,CAL),
 'kaddressbook org.kde.kaddressbook':(CAFE,rect(4.500,3,14,16,3)+circle(11.500,9,2.500)+path('M8 15.500q.500-3 3.500-3t3.500 3M3 7H6M3 15H6')),
 'akregator org.kde.akregator':(ORANGE,path('M4 4.500q13.500 0 13.500 13.500M4 10q8 0 8 8')+circle(5,17,1.2)),
 'filelight org.kde.filelight':(SUNSET,circle(11,11,8.5)+circle(11,11,3.5)+path('M11 2.500V7.500M18 15.500L14 13')),
 'kfind org.kde.kfind':(CYAN,MAGNIFIER),
 'accessories-character-map org.kde.kcharselect':(SLATE,path('M4 17L9 5L14 17M5.800 13H12.200M15 8q4-1 4 2.500V17q-4 1.500-4.500-1.500q0-3 4.500-2.500')),
 'kmenuedit org.kde.kmenuedit':(GRAY,path('M4 6H18M4 11H18M4 16H11M15.500 19L19.500 15L17.500 13L13.500 17V19Z')),
 'partitionmanager org.kde.partitionmanager':(TEAL,circle(11,11,8.5)+path('M11 2.500V11L17 17')),
 'ksystemlog org.kde.ksystemlog org.kde.kjournaldbrowser kjournaldbrowser':(SLATE,DOC+path('M8 10H14M8 13H14M8 16H11')),
 'kwalletmanager org.kde.kwalletmanager5':(CAFE,rect(2.500,5,17,13,3)+path('M2.500 8.500H19.500M14 13H16')),
 'kleopatra org.kde.kleopatra kgpg org.kde.kgpg':(GREEN,KEY),
 'org.kde.skanpage skanpage org.kde.skanlite skanlite':(SLATE,path('M3 12H19M5 12V4.500L13 3M3 12V17q0 1.500 1.500 1.500h13q1.500 0 1.500-1.500V12M6 15.500H6.100')),
 'krfb org.kde.krfb':(TEAL,SCREEN+path('M8 10H14M12 8L14 10L12 12')),
 'krdc org.kde.krdc':(BLUE,SCREEN+path('M7 7L13 9.500L10.500 10.500L9.500 13Z')),
 'kdeconnect org.kde.kdeconnect.app org.kde.kdeconnect':(BLUE,rect(6.500,2.500,9,17,2.500)+path('M10 16.500H12')),
 'help-browser khelpcenter org.kde.khelpcenter':(BLUE,circle(11,11,8.5)+path('M8.500 8.500q0-2.500 2.500-2.500t2.500 2.500q0 1.500-1.500 2.300q-1 .600-1 2M11 16V16.100')),
 'neochat org.kde.neochat konversation org.kde.konversation':(PURPLE,CHAT),
 'ktorrent org.kde.ktorrent':(GREEN,DOWN),
 'kget org.kde.kget':(BLUE,DOWN),
 'konqueror org.kde.konqueror falkon org.kde.falkon':(MARINO,GLOBE),
 'k3b org.kde.k3b':(RED,circle(11,11,8.5)+circle(11,11,2.500)+path('M13.500 4.500q3 1.500 4 4.500')),
 'org.kde.isoimagewriter':(ORANGE,path('M7.500 8V3H14.500V8M5.500 8H16.500V16q0 3-3 3h-5q-3 0-3-3ZM9.500 5.500H9.600M12.500 5.500H12.600')),
 'kclock org.kde.kclock':(NEGRO,circle(11,11,8.5)+path('M11 6V11L14.500 13')),
 'kweather org.kde.kweather':(CYAN,CLOUD),
 'krecorder org.kde.krecorder':(RED,MIC),
 'kmag org.kde.kmag':(SLATE,MAGNIFIER+path('M7 9.500H12M9.500 7V12')),
 'kmouth org.kde.kmouth':(PINK,CHAT+path('M7 9H15M7 11.500H12')),
 'kmousetool org.kde.kmousetool':(GRAY,MOUSE),
 'sweeper org.kde.sweeper':(CYAN,path('M17 3L11 10M8 9.500L13 13.500L10.500 19H3.500L5 14ZM7 19L8.500 15.500')),
 'preferences-desktop-emoticons org.kde.plasma.emojier':(ORANGE,circle(11,11,8.5)+path('M7.500 13q3.500 4 7 0M8 8.500V9M14 8.500V9')),
 'sieveeditor org.kde.sieveeditor':(PURPLE,MAIL),
 'kfontview org.kde.kfontview':(SLATE,path('M4 18L11 4L18 18M6.800 13H15.200')),
 'kompare org.kde.kompare':(INDIGO,rect(3,4,16,14,3)+path('M11 4V18M5.500 9H8.500M13.500 13H16.500M15 11.500V14.500')),
 'kdevelop org.kde.kdevelop':(NEGRO,path('M8 6L3 11L8 16M14 6L19 11L14 16')),
}
assert not set(' '.join(APPS_KDE).split()) & set(' '.join(PREFS).split())
PREFS.update(APPS_KDE)
shutil.rmtree(os.path.join(base,'apps'),ignore_errors=True)
for names,((top,low),d) in PREFS.items():
    for n in names.split():
        put('apps/scalable',n,f'<path d="{forma(.5,.5,21)}" fill="url(#t)"/>'
            f'<g transform="translate(11 11) scale(0.68) translate(-11 -11)" fill="none" stroke="#ffffff" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round">{d}</g>{brillo(.5,.5,21)}',22,
            f'<defs><linearGradient id="t" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{top}"/><stop offset="1" stop-color="{low}"/></linearGradient></defs>',caja='0.5 0.5 21 21')

# iconos con dibujo propio (src/tema/propios): sustituyen al mosaico en todos los nombres de su app
propios=os.path.join(os.path.dirname(base),'propios')
for names in PREFS:
    lista=names.split()
    dibujo=next((os.path.join(propios,n+'.svg') for n in lista if os.path.exists(os.path.join(propios,n+'.svg'))),None)
    if dibujo:
        for n in lista:
            shutil.copyfile(dibujo,os.path.join(base,'apps/scalable',n+'.svg'))

# GTK rellena las formas de los iconos "-symbolic" y no pinta los trazos: este va relleno
open(os.path.join(base,'actions/symbolic/open-menu-symbolic.svg'),'w').write(
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 22 22" width="22" height="22"><style id="current-color-scheme" type="text/css">.ColorScheme-Text{color:#e8e8ec}</style>'
    '<g class="ColorScheme-Text" fill="currentColor">'+''.join(f'<rect x="3.2" y="{y}" width="15.6" height="1.6" rx="0.8"/>' for y in (5.2,10.2,15.2))+'</g></svg>')
